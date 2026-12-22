import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api_config.dart';

/// Live AI Provider status & configuration fetched from Admin Panel backend.
class AdminAiConfig {
  final bool isEnabled;
  final bool hasServerConfig;
  final String geminiApiKey;
  final String imageModel;
  final String videoModel;
  final String billingMode; // 'free' | 'paid'
  final bool isFreeTier;
  final int purchasedTokens;
  final int usedTokens;
  final int? remainingTokens;
  final bool quotaExhausted;
  final String quotaErrorMessage;

  const AdminAiConfig({
    this.isEnabled = true,
    this.hasServerConfig = false,
    this.geminiApiKey = '',
    this.imageModel = GeminiMediaAIService.defaultImageModel,
    this.videoModel = GeminiMediaAIService.defaultVideoModel,
    this.billingMode = 'free',
    this.isFreeTier = true,
    this.purchasedTokens = 0,
    this.usedTokens = 0,
    this.remainingTokens,
    this.quotaExhausted = false,
    this.quotaErrorMessage = '',
  });
}

/// Supported AI media task modes.
enum GeminiMediaMode {
  generateImage,
  editImage,
  generateVideo,
  editVideo,
}

/// Result returned from a Gemini image or video generation/editing operation.
class GeminiMediaResult {
  final String localFilePath;
  final bool isVideo;
  final String mimeType;
  final String? assistantText;
  final String? interactionId;
  final String modelUsed;
  final String aspectRatio;
  final int inputTokens;
  final int outputTokens;
  final int totalTokens;

  const GeminiMediaResult({
    required this.localFilePath,
    required this.isVideo,
    required this.mimeType,
    required this.modelUsed,
    required this.aspectRatio,
    this.assistantText,
    this.interactionId,
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.totalTokens = 0,
  });
}

/// Cancellation handle allowing the UI to abort long-running video polling.
class GeminiCancelToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}

class GeminiApiException implements Exception {
  final String message;
  final int? statusCode;
  const GeminiApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// Unified Google Gemini Media AI Service powering:
/// - Image Generation & Conversational Image Editing via Nano Banana 2.1 (`gemini-nano-banana-2.1`)
///   with automatic fallback to `gemini-3.1-flash-image` / `gemini-2.5-flash-image` (`generateContent`).
/// - Video Generation (text-to-video, image-to-video) & Video-to-Video Editing with synchronized
///   native audio via Gemini Omni 1.2 Flash (`gemini-omni-1.2-flash`) over the Interactions API
///   and Gemini Files API resumable uploads.
class GeminiMediaAIService {
  GeminiMediaAIService._();
  static final GeminiMediaAIService instance = GeminiMediaAIService._();

  static const String _baseHost = 'https://generativelanguage.googleapis.com';
  static const String _prefsApiKey = 'gemini_media_api_key';
  static const String _prefsImageModel = 'gemini_media_image_model';
  static const String _prefsVideoModel = 'gemini_media_video_model';

  /// Optional compile-time key via `--dart-define=GEMINI_API_KEY=...` or paste directly here.
  static const String defaultApiKey = String.fromEnvironment(
    'GEMINI_API_KEY',
    defaultValue: '',
  );

  static const String defaultImageModel = 'gemini-nano-banana-2.1';
  static const List<String> fallbackImageModels = [
    'gemini-3.1-flash-image',
    'gemini-2.5-flash-image',
  ];

  static const String defaultVideoModel = 'gemini-omni-1.2-flash';
  static const List<String> fallbackVideoModels = [
    'gemini-omni-flash-preview',
  ];

  // --- Admin Panel Remote Config & Balance Tokens ---

  AdminAiConfig? _cachedAdminConfig;
  AdminAiConfig? get cachedAdminConfig => _cachedAdminConfig;

  Future<Map<String, String>> _getLoggedInIdentity() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final email = (prefs.getString('userEmail') ?? '').trim();
      final username = (prefs.getString('userName') ?? prefs.getString('shopName') ?? '').trim();
      return {'email': email, 'username': username};
    } catch (_) {
      return {'email': '', 'username': ''};
    }
  }

  /// Fetches Admin-configured Gemini API key, models, Free/Paid plan, and quota alert status.
  Future<AdminAiConfig> fetchAdminConfig() async {
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/ai/config');
      final res = await http.get(uri).timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(res.body);
        final String mode = (data['billingMode'] ?? 'free').toString().toLowerCase();
        final cfg = AdminAiConfig(
          isEnabled: data['isEnabled'] != false,
          hasServerConfig: true,
          geminiApiKey: (data['geminiApiKey'] ?? '').toString().trim(),
          imageModel: (data['imageModel'] ?? defaultImageModel).toString().trim(),
          videoModel: (data['videoModel'] ?? defaultVideoModel).toString().trim(),
          billingMode: mode == 'paid' ? 'paid' : 'free',
          isFreeTier: mode != 'paid',
          purchasedTokens: (data['purchasedTokens'] as num?)?.toInt() ?? 0,
          usedTokens: (data['usedTokens'] as num?)?.toInt() ?? 0,
          remainingTokens: (data['remainingTokens'] as num?)?.toInt(),
          quotaExhausted: data['quotaExhausted'] == true,
          quotaErrorMessage: (data['quotaErrorMessage'] ?? '').toString(),
        );
        _cachedAdminConfig = cfg;
        return cfg;
      }
    } catch (e) {
      debugPrint('[GeminiMediaAI] Failed to fetch Admin Panel AI config: $e');
    }

    // Fallback to local saved settings if server is unreachable
    final localKey = await getLocalOverrideApiKey();
    final localImg = await getImageModel();
    final localVid = await getVideoModel();
    final fallback = AdminAiConfig(
      isEnabled: true,
      hasServerConfig: false,
      geminiApiKey: localKey,
      imageModel: localImg,
      videoModel: localVid,
    );
    _cachedAdminConfig = fallback;
    return fallback;
  }

  String _actionTypeForMode(GeminiMediaMode mode) {
    switch (mode) {
      case GeminiMediaMode.generateImage:
        return 'generate_image';
      case GeminiMediaMode.editImage:
        return 'edit_image';
      case GeminiMediaMode.generateVideo:
        return 'generate_video';
      case GeminiMediaMode.editVideo:
        return 'edit_video';
    }
  }

  /// Reports actual Gemini API token usage to Admin Panel after a successful generation/edit.
  Future<void> reportUsageToAdmin({
    required GeminiMediaMode mode,
    required GeminiMediaResult result,
    required String prompt,
  }) async {
    final identity = await _getLoggedInIdentity();
    try {
      await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/ai/report-usage'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'actionType': _actionTypeForMode(mode),
              'modelUsed': result.modelUsed,
              'prompt': prompt,
              'username': identity['username'],
              'email': identity['email'],
              'inputTokens': result.inputTokens,
              'outputTokens': result.outputTokens,
              'totalTokens': result.totalTokens,
            }),
          )
          .timeout(const Duration(seconds: 10));
    } catch (e) {
      debugPrint('[GeminiMediaAI] reportUsageToAdmin warning: $e');
    }
  }

  /// Notifies Admin Panel immediately when Google Gemini API returns 429 / billing quota exhausted.
  Future<void> reportQuotaExhaustedToAdmin({
    required GeminiMediaMode mode,
    required String modelUsed,
    required String prompt,
    required String errorMessage,
  }) async {
    final identity = await _getLoggedInIdentity();
    try {
      await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/ai/report-quota-exhausted'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'actionType': _actionTypeForMode(mode),
              'modelUsed': modelUsed,
              'prompt': prompt,
              'username': identity['username'],
              'email': identity['email'],
              'errorMessage': errorMessage,
            }),
          )
          .timeout(const Duration(seconds: 10));
    } catch (e) {
      debugPrint('[GeminiMediaAI] reportQuotaExhaustedToAdmin warning: $e');
    }
  }

  /// Checks if an API error indicates Gemini provider quota/credits are exhausted.
  bool isQuotaExhaustedError(Object err) {
    if (err is GeminiApiException) {
      if (err.statusCode == 429 || err.statusCode == 402) return true;
      final lower = err.message.toLowerCase();
      return lower.contains('quota') ||
          lower.contains('resource_exhausted') ||
          lower.contains('billing') ||
          lower.contains('credit') ||
          lower.contains('rate limit');
    }
    final lower = err.toString().toLowerCase();
    return lower.contains('quota') || lower.contains('resource_exhausted') || lower.contains('429');
  }

  // --- API Key & Model Persistence ---

  Future<String> getLocalOverrideApiKey() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsApiKey)?.trim() ?? '';
      if (saved.isNotEmpty) return saved;
    } catch (_) {}
    return defaultApiKey.trim();
  }

  /// Resolves the active Gemini API key: Admin Panel server key first, then local device override.
  Future<String> getApiKey() async {
    if (_cachedAdminConfig != null && _cachedAdminConfig!.geminiApiKey.isNotEmpty) {
      return _cachedAdminConfig!.geminiApiKey;
    }
    final local = await getLocalOverrideApiKey();
    if (local.isNotEmpty) return local;
    final fetched = await fetchAdminConfig();
    if (fetched.geminiApiKey.isNotEmpty) return fetched.geminiApiKey;
    return local;
  }

  Future<void> saveApiKey(String apiKey) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      await prefs.remove(_prefsApiKey);
    } else {
      await prefs.setString(_prefsApiKey, trimmed);
    }
  }

  Future<String> getImageModel() async {
    if (_cachedAdminConfig != null &&
        _cachedAdminConfig!.hasServerConfig &&
        _cachedAdminConfig!.imageModel.isNotEmpty) {
      return _cachedAdminConfig!.imageModel;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsImageModel)?.trim() ?? '';
      if (saved.isNotEmpty) return saved;
    } catch (_) {}
    return defaultImageModel;
  }

  Future<String> getVideoModel() async {
    if (_cachedAdminConfig != null &&
        _cachedAdminConfig!.hasServerConfig &&
        _cachedAdminConfig!.videoModel.isNotEmpty) {
      return _cachedAdminConfig!.videoModel;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsVideoModel)?.trim() ?? '';
      if (saved.isNotEmpty) return saved;
    } catch (_) {}
    return defaultVideoModel;
  }

  Future<void> saveModels({String? imageModel, String? videoModel}) async {
    final prefs = await SharedPreferences.getInstance();
    if (imageModel != null && imageModel.trim().isNotEmpty) {
      await prefs.setString(_prefsImageModel, imageModel.trim());
    }
    if (videoModel != null && videoModel.trim().isNotEmpty) {
      await prefs.setString(_prefsVideoModel, videoModel.trim());
    }
  }

  // --- Local Storage Helpers ---

  Future<Directory> _mediaOutputDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}${Platform.pathSeparator}ai_generated_media');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<String> _saveBytesToFile(Uint8List bytes, String ext, {String prefix = 'gemini'}) async {
    final dir = await _mediaOutputDir();
    final cleanExt = ext.replaceAll('.', '');
    final fileName = '${prefix}_${DateTime.now().millisecondsSinceEpoch}.$cleanExt';
    final file = File('${dir.path}${Platform.pathSeparator}$fileName');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  String _mimeTypeForPath(String path, {required bool isVideo}) {
    final lower = path.toLowerCase();
    if (isVideo) {
      if (lower.endsWith('.mov')) return 'video/quicktime';
      if (lower.endsWith('.webm')) return 'video/webm';
      if (lower.endsWith('.3gp')) return 'video/3gpp';
      if (lower.endsWith('.mpeg') || lower.endsWith('.mpg')) return 'video/mpeg';
      if (lower.endsWith('.wmv')) return 'video/wmv';
      if (lower.endsWith('.flv')) return 'video/x-flv';
      return 'video/mp4';
    } else {
      if (lower.endsWith('.png')) return 'image/png';
      if (lower.endsWith('.webp')) return 'image/webp';
      if (lower.endsWith('.gif')) return 'image/gif';
      return 'image/jpeg';
    }
  }

  String _extForMime(String mime, {required bool isVideo}) {
    final lower = mime.toLowerCase();
    if (isVideo) {
      if (lower.contains('webm')) return 'webm';
      if (lower.contains('quicktime')) return 'mov';
      return 'mp4';
    } else {
      if (lower.contains('png')) return 'png';
      if (lower.contains('webp')) return 'webp';
      return 'jpg';
    }
  }

  /// Resolves a local file path or HTTP URL into bytes.
  Future<Uint8List> _readMediaBytes(String pathOrUrl) async {
    if (pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://')) {
      final res = await http.get(Uri.parse(pathOrUrl)).timeout(const Duration(seconds: 60));
      if (res.statusCode != 200) {
        throw GeminiApiException('Failed to download source media (HTTP ${res.statusCode}).');
      }
      return res.bodyBytes;
    }
    final file = File(pathOrUrl);
    if (!await file.exists()) {
      throw const GeminiApiException('Selected media file could not be found on device.');
    }
    return file.readAsBytes();
  }

  /// Ensures a video source is a local MP4 trimmed to <= 15s (Gemini Omni input limit).
  Future<File> _prepareVideoForUpload(
    String pathOrUrl, {
    Duration? trimStart,
    Duration? trimEnd,
    void Function(String status)? onStatus,
  }) async {
    File sourceFile;
    if (pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://')) {
      onStatus?.call('Downloading source video...');
      final bytes = await _readMediaBytes(pathOrUrl);
      final saved = await _saveBytesToFile(bytes, 'mp4', prefix: 'src_vid');
      sourceFile = File(saved);
    } else {
      sourceFile = File(pathOrUrl);
      if (!await sourceFile.exists()) {
        throw const GeminiApiException('Source video file does not exist.');
      }
    }

    // If clip has custom trim range or exceeds 15s, trim a clean <= 15s MP4 clip via FFmpeg.
    final bool needsTrim = trimStart != null && trimEnd != null && trimEnd > trimStart;
    final int startMs = needsTrim ? trimStart.inMilliseconds : 0;
    final int rawDurMs = needsTrim ? (trimEnd.inMilliseconds - startMs) : 15000;
    final int clampedDurMs = rawDurMs.clamp(1000, 15000);
    final int fileSizeBytes = await sourceFile.length();

    if (needsTrim || fileSizeBytes > 25 * 1024 * 1024) {
      onStatus?.call('Preparing video clip (up to 15s)...');
      final tempDir = await getTemporaryDirectory();
      final outPath = '${tempDir.path}${Platform.pathSeparator}gemini_in_${DateTime.now().millisecondsSinceEpoch}.mp4';
      final startSec = (startMs / 1000.0).toStringAsFixed(2);
      final durSec = (clampedDurMs / 1000.0).toStringAsFixed(2);

      final cmd =
          '-y -threads 2 -ss $startSec -i "${sourceFile.path}" -t $durSec '
          '-vf "scale=\'min(1280,iw)\':-2" -c:v libx264 -preset ultrafast -crf 24 '
          '-c:a aac -b:a 128k -movflags +faststart "$outPath"';
      final session = await FFmpegKit.execute(cmd);
      final rc = await session.getReturnCode();
      final outFile = File(outPath);
      if (rc != null && rc.isValueSuccess() && await outFile.exists() && await outFile.length() > 1000) {
        return outFile;
      }
    }

    return sourceFile;
  }

  // --- Gemini Files API (Resumable Upload + Polling + Download) ---

  /// Uploads a local media file to Gemini Files API and waits until state == ACTIVE.
  Future<Map<String, String>> uploadFileToGemini({
    required File file,
    required String mimeType,
    required String apiKey,
    void Function(String status)? onStatus,
    GeminiCancelToken? cancelToken,
  }) async {
    final int numBytes = await file.length();
    final String displayName = file.uri.pathSegments.isNotEmpty
        ? file.uri.pathSegments.last
        : 'media_${DateTime.now().millisecondsSinceEpoch}';

    onStatus?.call('Uploading media to Gemini (${(numBytes / (1024 * 1024)).toStringAsFixed(1)} MB)...');

    // Step 1: Initiate resumable upload session
    final startUri = Uri.parse('$_baseHost/upload/v1beta/files');
    final startRes = await http
        .post(
          startUri,
          headers: {
            'x-goog-api-key': apiKey,
            'X-Goog-Upload-Protocol': 'resumable',
            'X-Goog-Upload-Command': 'start',
            'X-Goog-Upload-Header-Content-Length': numBytes.toString(),
            'X-Goog-Upload-Header-Content-Type': mimeType,
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'file': {'display_name': displayName},
          }),
        )
        .timeout(const Duration(seconds: 45));

    if (startRes.statusCode < 200 || startRes.statusCode >= 300) {
      throw GeminiApiException(
        'Failed to start Gemini file upload: ${_extractErrorMessage(startRes.body, startRes.statusCode)}',
        statusCode: startRes.statusCode,
      );
    }

    String? uploadUrl;
    startRes.headers.forEach((k, v) {
      if (k.toLowerCase() == 'x-goog-upload-url') {
        uploadUrl = v;
      }
    });
    if (uploadUrl == null || uploadUrl!.isEmpty) {
      throw const GeminiApiException('Gemini upload server did not return an upload URL.');
    }

    if (cancelToken?.isCancelled == true) {
      throw const GeminiApiException('Request cancelled.');
    }

    // Step 2: Upload raw binary bytes and finalize
    final bytes = await file.readAsBytes();
    final uploadRes = await http
        .post(
          Uri.parse(uploadUrl!),
          headers: {
            'Content-Length': bytes.length.toString(),
            'X-Goog-Upload-Offset': '0',
            'X-Goog-Upload-Command': 'upload, finalize',
            'Content-Type': mimeType,
          },
          body: bytes,
        )
        .timeout(const Duration(minutes: 4));

    if (uploadRes.statusCode < 200 || uploadRes.statusCode >= 300) {
      throw GeminiApiException(
        'Failed to upload file bytes: ${_extractErrorMessage(uploadRes.body, uploadRes.statusCode)}',
        statusCode: uploadRes.statusCode,
      );
    }

    final Map<String, dynamic> uploadJson = jsonDecode(uploadRes.body);
    final Map<String, dynamic> fileObj =
        (uploadJson['file'] is Map<String, dynamic>) ? uploadJson['file'] : uploadJson;

    String fileName = (fileObj['name'] ?? '').toString();
    String fileUri = (fileObj['uri'] ?? '').toString();
    String state = (fileObj['state'] ?? 'ACTIVE').toString().toUpperCase();

    if (fileUri.isEmpty && fileName.isNotEmpty) {
      fileUri = '$_baseHost/v1beta/$fileName';
    }

    // Step 3: Poll until file state is ACTIVE (videos require server processing)
    int pollAttempts = 0;
    while (state == 'PROCESSING' && pollAttempts < 45) {
      if (cancelToken?.isCancelled == true) {
        throw const GeminiApiException('Request cancelled.');
      }
      onStatus?.call('Processing uploaded video on Gemini...');
      await Future.delayed(const Duration(seconds: 3));
      pollAttempts++;

      final String cleanName = fileName.startsWith('files/') ? fileName : 'files/$fileName';
      final getRes = await http
          .get(
            Uri.parse('$_baseHost/v1beta/$cleanName'),
            headers: {'x-goog-api-key': apiKey},
          )
          .timeout(const Duration(seconds: 30));

      if (getRes.statusCode == 200) {
        final Map<String, dynamic> info = jsonDecode(getRes.body);
        final Map<String, dynamic> f = (info['file'] is Map<String, dynamic>) ? info['file'] : info;
        state = (f['state'] ?? 'ACTIVE').toString().toUpperCase();
        if (f['uri'] != null && f['uri'].toString().isNotEmpty) {
          fileUri = f['uri'].toString();
        }
      }
    }

    if (state == 'FAILED') {
      throw const GeminiApiException('Gemini failed to process the uploaded video.');
    }

    return {
      'uri': fileUri,
      'name': fileName,
      'mimeType': mimeType,
    };
  }

  /// Downloads a Gemini Files API resource URI (waiting for ACTIVE if needed) to local storage.
  Future<String> _downloadGeminiFileUri({
    required String uri,
    required String apiKey,
    required String ext,
    required bool isVideo,
    void Function(String status)? onStatus,
    GeminiCancelToken? cancelToken,
  }) async {
    // If URI points to generativelanguage Files API, verify ACTIVE state first
    if (uri.contains('generativelanguage.googleapis.com') && uri.contains('/files/')) {
      final cleanBase = uri.split('?').first.replaceAll(':download', '');
      for (int i = 0; i < 20; i++) {
        if (cancelToken?.isCancelled == true) {
          throw const GeminiApiException('Request cancelled.');
        }
        try {
          final metaRes = await http
              .get(Uri.parse(cleanBase), headers: {'x-goog-api-key': apiKey})
              .timeout(const Duration(seconds: 20));
          if (metaRes.statusCode == 200) {
            final meta = jsonDecode(metaRes.body);
            final f = (meta is Map<String, dynamic> && meta['file'] is Map<String, dynamic>)
                ? meta['file'] as Map<String, dynamic>
                : (meta is Map<String, dynamic> ? meta : <String, dynamic>{});
            final st = (f['state'] ?? 'ACTIVE').toString().toUpperCase();
            if (st == 'ACTIVE') break;
            if (st == 'FAILED') {
              throw const GeminiApiException('Generated media file failed server finalization.');
            }
            onStatus?.call('Finalizing generated media...');
            await Future.delayed(const Duration(seconds: 3));
          } else {
            break;
          }
        } catch (e) {
          if (e is GeminiApiException) rethrow;
          break;
        }
      }
    }

    onStatus?.call(isVideo ? 'Downloading generated video...' : 'Downloading generated image...');

    // Build candidate download URLs for Gemini Files API
    final List<String> candidates = [];
    if (uri.contains('generativelanguage.googleapis.com')) {
      final cleanBase = uri.split('?').first;
      if (cleanBase.endsWith(':download')) {
        candidates.add('$cleanBase?alt=media');
      } else {
        candidates.add('$cleanBase:download?alt=media');
        candidates.add('$cleanBase?alt=media');
      }
      if (!candidates.contains(uri)) candidates.add(uri);
    } else {
      candidates.add(uri);
    }

    http.Response? lastRes;
    for (final dlUrl in candidates) {
      final headers = <String, String>{};
      if (dlUrl.contains('generativelanguage.googleapis.com')) {
        headers['x-goog-api-key'] = apiKey;
      }
      final res = await http
          .get(Uri.parse(dlUrl), headers: headers)
          .timeout(const Duration(minutes: 3));
      lastRes = res;
      if (res.statusCode == 200 && res.bodyBytes.length > 256) {
        final contentType = (res.headers['content-type'] ?? '').toLowerCase();
        // Guard against accidentally saving JSON metadata instead of binary media
        if (!contentType.contains('application/json')) {
          return _saveBytesToFile(
            res.bodyBytes,
            ext,
            prefix: isVideo ? 'gemini_vid' : 'gemini_img',
          );
        }
      }
    }

    throw GeminiApiException(
      'Could not download generated media (HTTP ${lastRes?.statusCode ?? 0}).',
      statusCode: lastRes?.statusCode,
    );
  }

  // --- IMAGE GENERATION & IMAGE EDITING (Nano Banana 2.1 + Fallbacks) ---

  /// Generates a new image OR edits an existing image via Gemini Nano Banana 2.1.
  /// Supports single-turn editing with a local/network image AND multi-turn editing via [previousInteractionId].
  Future<GeminiMediaResult> generateOrEditImage({
    required String prompt,
    String? sourceImagePath,
    String? previousInteractionId,
    String aspectRatio = '9:16',
    String imageSize = '1K',
    void Function(String status)? onStatus,
    GeminiCancelToken? cancelToken,
  }) async {
    final apiKey = await getApiKey();
    final bool isFreePlan = _cachedAdminConfig == null || _cachedAdminConfig!.isFreeTier;

    if (apiKey.isEmpty) {
      if (isFreePlan) {
        if (sourceImagePath != null && sourceImagePath.isNotEmpty) {
          return _editImageFree(
            prompt: prompt,
            sourceImagePath: sourceImagePath,
            aspectRatio: aspectRatio,
            onStatus: onStatus,
          );
        }
        return _generateImageFree(
          prompt: prompt,
          aspectRatio: aspectRatio,
          onStatus: onStatus,
        );
      }
      throw const GeminiApiException('Gemini API key not configured in Admin Panel yet.');
    }

    final String primaryModel = await getImageModel();
    String? base64Image;
    String? imageMime;

    if (sourceImagePath != null && sourceImagePath.isNotEmpty) {
      onStatus?.call('Reading source image...');
      final bytes = await _readMediaBytes(sourceImagePath);
      base64Image = base64Encode(bytes);
      imageMime = _mimeTypeForPath(sourceImagePath, isVideo: false);
    }

    // 1. Primary path: Gemini Interactions API with Nano Banana 2.1
    try {
      onStatus?.call(
        sourceImagePath != null || previousInteractionId != null
            ? 'Editing image with Nano Banana 2.1...'
            : 'Generating image with Nano Banana 2.1...',
      );
      return await _callInteractionsImage(
        apiKey: apiKey,
        model: primaryModel,
        prompt: prompt,
        base64Image: base64Image,
        imageMime: imageMime,
        previousInteractionId: previousInteractionId,
        aspectRatio: aspectRatio,
        imageSize: imageSize,
        onStatus: onStatus,
        cancelToken: cancelToken,
      );
    } on GeminiApiException catch (e) {
      // Do not fallback on authentication, billing, or safety errors (unless running FREE AI plan)
      if ((e.statusCode == 401 || e.statusCode == 403 || e.statusCode == 429) && !isFreePlan) {
        rethrow;
      }
      debugPrint('[GeminiMediaAI] Interactions image primary failed ($primaryModel): ${e.message}');
    }

    // 2. Fallback path: generateContent API with Nano Banana 2 / Gemini 2.5 Flash Image
    GeminiApiException? lastError;
    for (final fallbackModel in fallbackImageModels) {
      if (cancelToken?.isCancelled == true) {
        throw const GeminiApiException('Request cancelled.');
      }
      try {
        onStatus?.call('Switching to $fallbackModel...');
        return await _callGenerateContentImage(
          apiKey: apiKey,
          model: fallbackModel,
          prompt: prompt,
          base64Image: base64Image,
          imageMime: imageMime,
          aspectRatio: aspectRatio,
          imageSize: imageSize,
        );
      } on GeminiApiException catch (e) {
        lastError = e;
        if (e.statusCode == 401 || e.statusCode == 403 || e.statusCode == 429) {
          if (isFreePlan) break;
          rethrow;
        }
        debugPrint('[GeminiMediaAI] Fallback image model $fallbackModel failed: ${e.message}');
      }
    }

    if (isFreePlan) {
      debugPrint('[GeminiMediaAI] Falling back to Free AI Image Engine in FREE plan');
      if (sourceImagePath != null && sourceImagePath.isNotEmpty) {
        return _editImageFree(
          prompt: prompt,
          sourceImagePath: sourceImagePath,
          aspectRatio: aspectRatio,
          onStatus: onStatus,
        );
      }
      return _generateImageFree(
        prompt: prompt,
        aspectRatio: aspectRatio,
        onStatus: onStatus,
      );
    }

    throw lastError ?? const GeminiApiException('Image generation failed across Gemini models.');
  }

  Future<GeminiMediaResult> _callInteractionsImage({
    required String apiKey,
    required String model,
    required String prompt,
    String? base64Image,
    String? imageMime,
    String? previousInteractionId,
    required String aspectRatio,
    required String imageSize,
    void Function(String status)? onStatus,
    GeminiCancelToken? cancelToken,
  }) async {
    final String aspectHint = ' (aspect ratio $aspectRatio, high resolution $imageSize)';
    final dynamic inputPayload;
    if (base64Image != null) {
      inputPayload = [
        {'type': 'text', 'text': '$prompt$aspectHint'},
        {
          'type': 'image',
          'mime_type': imageMime ?? 'image/jpeg',
          'data': base64Image,
        },
      ];
    } else {
      inputPayload = '$prompt$aspectHint';
    }

    final Map<String, dynamic> body = {
      'model': model,
      'input': inputPayload,
      'response_modalities': ['image'],
    };
    if (previousInteractionId != null && previousInteractionId.isNotEmpty) {
      body['previous_interaction_id'] = previousInteractionId;
    }

    final res = await http
        .post(
          Uri.parse('$_baseHost/v1beta/interactions'),
          headers: {
            'x-goog-api-key': apiKey,
            'Content-Type': 'application/json',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 150));

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw GeminiApiException(
        _extractErrorMessage(res.body, res.statusCode),
        statusCode: res.statusCode,
      );
    }

    Map<String, dynamic> data = jsonDecode(res.body);
    final String? interactionId = data['id']?.toString();
    String status = (data['status'] ?? 'completed').toString().toLowerCase();

    // Poll if interaction ran asynchronously
    if (interactionId != null && (status == 'in_progress' || status == 'queued' || status == 'running')) {
      data = await _pollInteraction(
        interactionId: interactionId,
        apiKey: apiKey,
        onStatus: onStatus,
        cancelToken: cancelToken,
        label: 'Rendering image',
      );
    }

    final extracted = _extractMediaFromInteractionJson(data, expectVideo: false);
    final usage = _extractUsageTokens(data);
    if (extracted.base64Data != null && extracted.base64Data!.isNotEmpty) {
      final bytes = base64Decode(extracted.base64Data!);
      final mime = extracted.mimeType ?? 'image/png';
      final localPath = await _saveBytesToFile(bytes, _extForMime(mime, isVideo: false), prefix: 'gemini_img');
      return GeminiMediaResult(
        localFilePath: localPath,
        isVideo: false,
        mimeType: mime,
        assistantText: extracted.text,
        interactionId: data['id']?.toString() ?? interactionId,
        modelUsed: model,
        aspectRatio: aspectRatio,
        inputTokens: usage['input'] ?? 0,
        outputTokens: usage['output'] ?? 0,
        totalTokens: usage['total'] ?? 0,
      );
    }

    if (extracted.uri != null && extracted.uri!.isNotEmpty) {
      final mime = extracted.mimeType ?? 'image/png';
      final localPath = await _downloadGeminiFileUri(
        uri: extracted.uri!,
        apiKey: apiKey,
        ext: _extForMime(mime, isVideo: false),
        isVideo: false,
        onStatus: onStatus,
        cancelToken: cancelToken,
      );
      return GeminiMediaResult(
        localFilePath: localPath,
        isVideo: false,
        mimeType: mime,
        assistantText: extracted.text,
        interactionId: data['id']?.toString() ?? interactionId,
        modelUsed: model,
        aspectRatio: aspectRatio,
        inputTokens: usage['input'] ?? 0,
        outputTokens: usage['output'] ?? 0,
        totalTokens: usage['total'] ?? 0,
      );
    }

    throw GeminiApiException(
      extracted.text != null && extracted.text!.isNotEmpty
          ? extracted.text!
          : 'Gemini did not return an image in the response.',
    );
  }

  Future<GeminiMediaResult> _callGenerateContentImage({
    required String apiKey,
    required String model,
    required String prompt,
    String? base64Image,
    String? imageMime,
    required String aspectRatio,
    required String imageSize,
  }) async {
    final List<Map<String, dynamic>> parts = [
      {'text': prompt},
    ];
    if (base64Image != null) {
      parts.add({
        'inlineData': {
          'mimeType': imageMime ?? 'image/jpeg',
          'data': base64Image,
        },
      });
    }

    final Map<String, dynamic> genConfig = {
      'responseModalities': ['TEXT', 'IMAGE'],
      'imageConfig': {
        'aspectRatio': aspectRatio,
        if (model.contains('3.1') || model.contains('3-pro')) 'imageSize': imageSize,
      },
    };

    final res = await http
        .post(
          Uri.parse('$_baseHost/v1beta/models/$model:generateContent'),
          headers: {
            'x-goog-api-key': apiKey,
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'contents': [
              {'role': 'user', 'parts': parts},
            ],
            'generationConfig': genConfig,
          }),
        )
        .timeout(const Duration(seconds: 150));

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw GeminiApiException(
        _extractErrorMessage(res.body, res.statusCode),
        statusCode: res.statusCode,
      );
    }

    final Map<String, dynamic> data = jsonDecode(res.body);
    String? textOut;
    String? imgBase64;
    String imgMime = 'image/png';

    final candidates = data['candidates'];
    if (candidates is List && candidates.isNotEmpty) {
      final content = candidates[0]['content'];
      final respParts = content is Map ? content['parts'] : null;
      if (respParts is List) {
        for (final p in respParts) {
          if (p is Map) {
            if (p['text'] != null && p['text'].toString().trim().isNotEmpty) {
              textOut = (textOut == null) ? p['text'].toString().trim() : '$textOut\n${p['text']}';
            }
            final inline = p['inlineData'] ?? p['inline_data'];
            if (inline is Map && inline['data'] != null) {
              imgBase64 = inline['data'].toString();
              imgMime = (inline['mimeType'] ?? inline['mime_type'] ?? 'image/png').toString();
            }
          }
        }
      }
    }

    if (imgBase64 == null || imgBase64.isEmpty) {
      throw GeminiApiException(
        textOut != null && textOut.isNotEmpty
            ? textOut
            : 'No image data returned from $model.',
      );
    }

    final bytes = base64Decode(imgBase64);
    final localPath = await _saveBytesToFile(bytes, _extForMime(imgMime, isVideo: false), prefix: 'gemini_img');
    final usage = _extractUsageTokens(data);
    return GeminiMediaResult(
      localFilePath: localPath,
      isVideo: false,
      mimeType: imgMime,
      assistantText: textOut,
      modelUsed: model,
      aspectRatio: aspectRatio,
      inputTokens: usage['input'] ?? 0,
      outputTokens: usage['output'] ?? 0,
      totalTokens: usage['total'] ?? 0,
    );
  }

  // --- VIDEO GENERATION & VIDEO EDITING (Gemini Omni 1.2 Flash) ---

  /// Generates a new video (text-to-video or image-to-video) OR edits an existing video
  /// (video-to-video or multi-turn via [previousInteractionId]) using Gemini Omni 1.2 Flash.
  Future<GeminiMediaResult> generateOrEditVideo({
    required String prompt,
    String? referenceImagePath,
    String? sourceVideoPath,
    Duration? sourceTrimStart,
    Duration? sourceTrimEnd,
    String? previousInteractionId,
    String aspectRatio = '9:16',
    int durationSeconds = 5,
    String resolution = '720p',
    void Function(String status)? onStatus,
    GeminiCancelToken? cancelToken,
  }) async {
    final apiKey = await getApiKey();
    final bool isFreePlan = _cachedAdminConfig == null || _cachedAdminConfig!.isFreeTier;

    if (apiKey.isEmpty) {
      if (isFreePlan) {
        if (sourceVideoPath != null && sourceVideoPath.isNotEmpty) {
          return _editVideoFree(
            prompt: prompt,
            sourceVideoPath: sourceVideoPath,
            trimStart: sourceTrimStart,
            trimEnd: sourceTrimEnd,
            aspectRatio: aspectRatio,
            onStatus: onStatus,
          );
        }
        return _generateVideoFree(
          prompt: prompt,
          referenceImagePath: referenceImagePath,
          aspectRatio: aspectRatio,
          durationSeconds: durationSeconds,
          onStatus: onStatus,
        );
      }
      throw const GeminiApiException('Gemini API key not configured in Admin Panel yet.');
    }

    final int clampedDuration = durationSeconds.clamp(3, 15);
    final String primaryModel = await getVideoModel();
    final List<Map<String, dynamic>> inputItems = [];

    // Attach source video via Gemini Files API if performing video-to-video edit
    if (sourceVideoPath != null && sourceVideoPath.isNotEmpty && (previousInteractionId == null || previousInteractionId.isEmpty)) {
      final preparedFile = await _prepareVideoForUpload(
        sourceVideoPath,
        trimStart: sourceTrimStart,
        trimEnd: sourceTrimEnd,
        onStatus: onStatus,
      );
      final mime = _mimeTypeForPath(preparedFile.path, isVideo: true);
      final uploaded = await uploadFileToGemini(
        file: preparedFile,
        mimeType: mime,
        apiKey: apiKey,
        onStatus: onStatus,
        cancelToken: cancelToken,
      );
      inputItems.add({
        'type': 'video',
        'uri': uploaded['uri'],
        'mime_type': uploaded['mimeType'],
      });
    }

    // Attach reference image if animating an image (image-to-video) or guiding a video edit
    if (referenceImagePath != null && referenceImagePath.isNotEmpty) {
      onStatus?.call('Preparing reference image...');
      final imgBytes = await _readMediaBytes(referenceImagePath);
      final imgMime = _mimeTypeForPath(referenceImagePath, isVideo: false);
      inputItems.add({
        'type': 'image',
        'mime_type': imgMime,
        'data': base64Encode(imgBytes),
      });
    }

    inputItems.add({
      'type': 'text',
      'text': prompt,
    });

    final List<String> modelsToTry = [
      primaryModel,
      ...fallbackVideoModels.where((m) => m != primaryModel),
    ];

    GeminiApiException? lastError;
    for (final model in modelsToTry) {
      if (cancelToken?.isCancelled == true) {
        throw const GeminiApiException('Request cancelled.');
      }
      try {
        onStatus?.call('Submitting video task to $model...');
        return await _callInteractionsVideo(
          apiKey: apiKey,
          model: model,
          inputItems: inputItems,
          previousInteractionId: previousInteractionId,
          aspectRatio: aspectRatio,
          durationSeconds: clampedDuration,
          resolution: resolution,
          onStatus: onStatus,
          cancelToken: cancelToken,
        );
      } on GeminiApiException catch (e) {
        lastError = e;
        if (e.statusCode == 401 || e.statusCode == 403 || e.statusCode == 429) {
          if (isFreePlan) break;
          rethrow;
        }
        debugPrint('[GeminiMediaAI] Video model $model failed: ${e.message}');
      }
    }

    if (isFreePlan) {
      debugPrint('[GeminiMediaAI] Falling back to Free AI Video Engine in FREE plan');
      if (sourceVideoPath != null && sourceVideoPath.isNotEmpty) {
        return _editVideoFree(
          prompt: prompt,
          sourceVideoPath: sourceVideoPath,
          trimStart: sourceTrimStart,
          trimEnd: sourceTrimEnd,
          aspectRatio: aspectRatio,
          onStatus: onStatus,
        );
      }
      return _generateVideoFree(
        prompt: prompt,
        referenceImagePath: referenceImagePath,
        aspectRatio: aspectRatio,
        durationSeconds: durationSeconds,
        onStatus: onStatus,
      );
    }

    throw lastError ?? const GeminiApiException('Video generation/editing failed.');
  }

  Future<GeminiMediaResult> _callInteractionsVideo({
    required String apiKey,
    required String model,
    required List<Map<String, dynamic>> inputItems,
    String? previousInteractionId,
    required String aspectRatio,
    required int durationSeconds,
    required String resolution,
    void Function(String status)? onStatus,
    GeminiCancelToken? cancelToken,
  }) async {
    // Embed duration, aspect ratio & resolution guidance cleanly in prompt text for Gemini Omni Interactions API
    final String videoSpec = ' ($aspectRatio aspect ratio, $resolution, $durationSeconds seconds with synchronized audio)';
    final List<Map<String, dynamic>> enrichedInputs = inputItems.map((item) {
      if (item['type'] == 'text') {
        return {'type': 'text', 'text': '${item['text']}$videoSpec'};
      }
      return item;
    }).toList();

    final Map<String, dynamic> body = {
      'model': model,
      'background': true,
      'input': enrichedInputs.length == 1 && enrichedInputs.first['type'] == 'text'
          ? enrichedInputs.first['text']
          : enrichedInputs,
      'response_modalities': ['video'],
    };
    if (previousInteractionId != null && previousInteractionId.isNotEmpty) {
      body['previous_interaction_id'] = previousInteractionId;
    }

    http.Response res = await http
        .post(
          Uri.parse('$_baseHost/v1beta/interactions'),
          headers: {
            'x-goog-api-key': apiKey,
            'Content-Type': 'application/json',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 120));

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw GeminiApiException(
        _extractErrorMessage(res.body, res.statusCode),
        statusCode: res.statusCode,
      );
    }

    Map<String, dynamic> data = jsonDecode(res.body);
    final String? interactionId = data['id']?.toString();
    String status = (data['status'] ?? '').toString().toLowerCase();

    if (interactionId != null && status != 'completed' && status != 'succeeded') {
      data = await _pollInteraction(
        interactionId: interactionId,
        apiKey: apiKey,
        onStatus: onStatus,
        cancelToken: cancelToken,
        label: 'Generating video & audio',
      );
    }

    final extracted = _extractMediaFromInteractionJson(data, expectVideo: true);
    final usage = _extractUsageTokens(data);
    final String mime = extracted.mimeType ?? 'video/mp4';

    if (extracted.uri != null && extracted.uri!.isNotEmpty) {
      final localPath = await _downloadGeminiFileUri(
        uri: extracted.uri!,
        apiKey: apiKey,
        ext: _extForMime(mime, isVideo: true),
        isVideo: true,
        onStatus: onStatus,
        cancelToken: cancelToken,
      );
      return GeminiMediaResult(
        localFilePath: localPath,
        isVideo: true,
        mimeType: mime,
        assistantText: extracted.text,
        interactionId: data['id']?.toString() ?? interactionId,
        modelUsed: model,
        aspectRatio: aspectRatio,
        inputTokens: usage['input'] ?? 0,
        outputTokens: usage['output'] ?? 0,
        totalTokens: usage['total'] ?? 0,
      );
    }

    if (extracted.base64Data != null && extracted.base64Data!.isNotEmpty) {
      onStatus?.call('Saving generated video...');
      final bytes = base64Decode(extracted.base64Data!);
      final localPath = await _saveBytesToFile(bytes, _extForMime(mime, isVideo: true), prefix: 'gemini_vid');
      return GeminiMediaResult(
        localFilePath: localPath,
        isVideo: true,
        mimeType: mime,
        assistantText: extracted.text,
        interactionId: data['id']?.toString() ?? interactionId,
        modelUsed: model,
        aspectRatio: aspectRatio,
        inputTokens: usage['input'] ?? 0,
        outputTokens: usage['output'] ?? 0,
        totalTokens: usage['total'] ?? 0,
      );
    }

    throw GeminiApiException(
      extracted.text != null && extracted.text!.isNotEmpty
          ? extracted.text!
          : 'Gemini completed without returning a video output.',
    );
  }

  /// Polls `GET /v1beta/interactions/{id}` until status is `completed` or `failed`.
  Future<Map<String, dynamic>> _pollInteraction({
    required String interactionId,
    required String apiKey,
    required String label,
    void Function(String status)? onStatus,
    GeminiCancelToken? cancelToken,
  }) async {
    final Stopwatch stopwatch = Stopwatch()..start();
    const int maxPolls = 120; // up to ~8 minutes for heavy 15s videos

    for (int i = 0; i < maxPolls; i++) {
      if (cancelToken?.isCancelled == true) {
        throw const GeminiApiException('Request cancelled.');
      }

      await Future.delayed(Duration(seconds: i < 5 ? 3 : 4));
      if (cancelToken?.isCancelled == true) {
        throw const GeminiApiException('Request cancelled.');
      }

      final elapsed = stopwatch.elapsed.inSeconds;
      onStatus?.call('$label... (${elapsed}s)');

      final pollRes = await http
          .get(
            Uri.parse('$_baseHost/v1beta/interactions/$interactionId'),
            headers: {'x-goog-api-key': apiKey},
          )
          .timeout(const Duration(seconds: 30));

      if (pollRes.statusCode < 200 || pollRes.statusCode >= 300) {
        throw GeminiApiException(
          'Error checking generation status: ${_extractErrorMessage(pollRes.body, pollRes.statusCode)}',
          statusCode: pollRes.statusCode,
        );
      }

      final Map<String, dynamic> data = jsonDecode(pollRes.body);
      final String st = (data['status'] ?? '').toString().toLowerCase();

      if (st == 'completed' || st == 'succeeded' || st == 'done') {
        return data;
      }
      if (st == 'failed' || st == 'cancelled' || st == 'canceled' || st == 'error') {
        final errDetail = _extractErrorMessage(pollRes.body, pollRes.statusCode);
        final bool isQuota = errDetail.toLowerCase().contains('resource_exhausted') ||
            errDetail.toLowerCase().contains('quota') ||
            pollRes.body.toLowerCase().contains('resource_exhausted');
        throw GeminiApiException(
          isQuota
              ? 'Gemini API quota / billing exhausted (RESOURCE_EXHAUSTED). Please enable billing or add credits at Google AI Studio.'
              : 'Generation $st: $errDetail',
          statusCode: isQuota ? 429 : pollRes.statusCode,
        );
      }
    }

    throw const GeminiApiException('Video generation timed out. Please try a shorter duration or prompt.');
  }

  // --- Defensive Recursive JSON Extraction (handles both `steps` and `outputs` schemas) ---

  _ExtractedMedia _extractMediaFromInteractionJson(
    Map<String, dynamic> root, {
    required bool expectVideo,
  }) {
    String? foundUri;
    String? foundBase64;
    String? foundMime;
    final List<String> texts = [];

    void scanNode(dynamic node) {
      if (node == null) return;
      if (node is List) {
        for (final item in node) {
          scanNode(item);
        }
        return;
      }
      if (node is! Map) return;

      final String type = (node['type'] ?? '').toString().toLowerCase();

      // Skip echoing user inputs
      if (type == 'user_input' || node['role'] == 'user') return;

      // Capture text output
      if (type == 'text' && node['text'] is String) {
        final t = (node['text'] as String).trim();
        if (t.isNotEmpty) texts.add(t);
      } else if (node['text'] is String && type.isEmpty) {
        final t = (node['text'] as String).trim();
        if (t.isNotEmpty) texts.add(t);
      }

      // Direct media node: { type: "video"|"image", uri: "...", data: "...", mime_type: "..." }
      final bool isTargetType = expectVideo
          ? (type == 'video' || (node['mime_type'] ?? node['mimeType'] ?? '').toString().startsWith('video/'))
          : (type == 'image' || (node['mime_type'] ?? node['mimeType'] ?? '').toString().startsWith('image/'));

      if (isTargetType) {
        final uri = (node['uri'] ?? node['file_uri'] ?? node['fileUri'] ?? node['url'])?.toString();
        final b64 = (node['data'] ?? node['bytes'])?.toString();
        final mime = (node['mime_type'] ?? node['mimeType'])?.toString();
        if (uri != null && uri.isNotEmpty) {
          foundUri = uri;
          if (mime != null) foundMime = mime;
        }
        if (b64 != null && b64.isNotEmpty) {
          foundBase64 = b64;
          if (mime != null) foundMime = mime;
        }
      }

      // Nested `video: { uri, data, mime_type }` or `image: { uri, data, mime_type }`
      final mediaKey = expectVideo ? 'video' : 'image';
      if (node[mediaKey] is Map) {
        final m = node[mediaKey] as Map;
        final uri = (m['uri'] ?? m['file_uri'] ?? m['url'])?.toString();
        final b64 = (m['data'] ?? m['bytes'])?.toString();
        final mime = (m['mime_type'] ?? m['mimeType'])?.toString();
        if (uri != null && uri.isNotEmpty) {
          foundUri = uri;
          if (mime != null) foundMime = mime;
        }
        if (b64 != null && b64.isNotEmpty) {
          foundBase64 = b64;
          if (mime != null) foundMime = mime;
        }
      }

      // Nested `inlineData` / `inline_data`
      final inline = node['inlineData'] ?? node['inline_data'];
      if (inline is Map && inline['data'] != null) {
        final mime = (inline['mimeType'] ?? inline['mime_type'] ?? '').toString();
        if ((expectVideo && mime.startsWith('video/')) || (!expectVideo && mime.startsWith('image/'))) {
          foundBase64 = inline['data'].toString();
          foundMime = mime;
        }
      }

      // Recurse into known container fields
      for (final key in ['steps', 'outputs', 'output', 'content', 'parts', 'candidates', 'result', 'output_video', 'output_image']) {
        if (node.containsKey(key)) {
          scanNode(node[key]);
        }
      }
    }

    scanNode(root);

    return _ExtractedMedia(
      uri: foundUri,
      base64Data: foundBase64,
      mimeType: foundMime,
      text: texts.isNotEmpty ? texts.join('\n') : null,
    );
  }

  /// Extracts real input/output/total tokens from Gemini Interactions API `usage` or `usageMetadata`.
  Map<String, int> _extractUsageTokens(Map<String, dynamic> data) {
    final dynamic u = data['usage'] ?? data['usageMetadata'] ?? data['usage_metadata'];
    if (u is Map) {
      final int input = ((u['input_tokens'] ?? u['promptTokenCount'] ?? u['total_input_tokens'] ?? 0) as num).toInt();
      final int output = ((u['output_tokens'] ?? u['candidatesTokenCount'] ?? u['total_output_tokens'] ?? 0) as num).toInt();
      int total = ((u['total_tokens'] ?? u['totalTokenCount'] ?? 0) as num).toInt();
      if (total == 0) total = input + output;
      return {'input': input, 'output': output, 'total': total};
    }
    return const {'input': 0, 'output': 0, 'total': 0};
  }

  String _extractErrorMessage(String body, int statusCode) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) {
        if (decoded['error'] is Map && decoded['error']['message'] != null) {
          return decoded['error']['message'].toString();
        }
        if (decoded['errors'] is List && (decoded['errors'] as List).isNotEmpty) {
          final firstErr = (decoded['errors'] as List).first;
          if (firstErr is Map) {
            final code = firstErr['code']?.toString() ?? '';
            final msg = firstErr['message']?.toString() ?? '';
            return code.isNotEmpty ? '$code: $msg' : msg;
          }
        }
        if (decoded['message'] != null) {
          return decoded['message'].toString();
        }
      }
    } catch (_) {}
    if (statusCode == 401 || statusCode == 403) {
      return 'Invalid or unauthorized Gemini API key (HTTP $statusCode).';
    }
    if (statusCode == 429) {
      return 'Gemini API quota or rate limit exceeded (HTTP 429).';
    }
    final snippet = body.length > 180 ? '${body.substring(0, 180)}...' : body;
    return 'HTTP $statusCode${snippet.isNotEmpty ? ': $snippet' : ''}';
  }

  // =========================================================================
  // BUILT-IN FREE AI ENGINE (Works out-of-the-box in FREE AI mode with 0 cost)
  // =========================================================================

  /// Conversational reply for greetings/questions (uses Gemini Flash if key exists, else free Pollinations text).
  Future<String> chatReply(String message) async {
    final apiKey = await getApiKey();
    if (apiKey.isNotEmpty) {
      try {
        final res = await http
            .post(
              Uri.parse('$_baseHost/v1beta/models/gemini-3.8-flash:generateContent'),
              headers: {
                'x-goog-api-key': apiKey,
                'Content-Type': 'application/json',
              },
              body: jsonEncode({
                'contents': [
                  {
                    'role': 'user',
                    'parts': [
                      {
                        'text':
                            'You are Gemini Studio inside a mobile Reels editor app that generates and edits images and videos. Reply concisely and helpfully to: $message',
                      },
                    ],
                  },
                ],
              }),
            )
            .timeout(const Duration(seconds: 20));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          final text = data['candidates']?[0]?['content']?['parts']?[0]?['text']?.toString().trim();
          if (text != null && text.isNotEmpty) return text;
        }
      } catch (_) {}
    }

    try {
      final encoded = Uri.encodeComponent(
        'Reply concisely in 2 sentences as a friendly AI Image & Video Studio assistant inside a Reels Editor app. User says: $message',
      );
      final res = await http
          .get(
            Uri.parse('https://text.pollinations.ai/$encoded'),
            headers: {'User-Agent': 'Mozilla/5.0'},
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200 && res.body.trim().isNotEmpty) {
        return res.body.trim();
      }
    } catch (_) {}

    return 'Hi! I am your AI Image & Video Studio. Pick Gen Image, Edit Image, Gen Video, or Edit Video above and describe what you want to create or edit!';
  }

  (int, int) _dimensionsForAspectRatio(String aspectRatio, {bool forVideo = false}) {
    switch (aspectRatio) {
      case '16:9':
        return forVideo ? (1280, 720) : (1024, 576);
      case '1:1':
        return (768, 768);
      case '4:5':
        return (768, 960);
      case '9:16':
      default:
        return forVideo ? (720, 1280) : (720, 1280);
    }
  }

  /// Free Text-to-Image generation (zero API key required) using Pollinations public image endpoint.
  Future<GeminiMediaResult> _generateImageFree({
    required String prompt,
    required String aspectRatio,
    void Function(String status)? onStatus,
  }) async {
    onStatus?.call('Generating image with Free AI...');
    final (w, h) = _dimensionsForAspectRatio(aspectRatio);
    final seed = DateTime.now().millisecondsSinceEpoch % 999999;
    final encoded = Uri.encodeComponent(prompt.trim());
    final url = 'https://image.pollinations.ai/prompt/$encoded?width=$w&height=$h&seed=$seed';

    final res = await http
        .get(Uri.parse(url), headers: {'User-Agent': 'Mozilla/5.0'})
        .timeout(const Duration(seconds: 60));

    if (res.statusCode != 200 || res.bodyBytes.length < 1500) {
      throw GeminiApiException(
        'Free AI image server is busy (HTTP ${res.statusCode}). Try again or add a paid Gemini API key in Admin Panel.',
        statusCode: res.statusCode,
      );
    }

    final localPath = await _saveBytesToFile(res.bodyBytes, 'jpg', prefix: 'free_img');
    return GeminiMediaResult(
      localFilePath: localPath,
      isVideo: false,
      mimeType: 'image/jpeg',
      assistantText: 'Generated with Free AI (no API cost). Tap Edit, Animate, or Add to Editor!',
      modelUsed: 'free-ai-image',
      aspectRatio: aspectRatio,
    );
  }

  /// Builds an FFmpeg visual style filter string matching natural-language edit prompts.
  String _ffmpegFilterForPrompt(String prompt, {required int width, required int height}) {
    final q = prompt.toLowerCase();
    final List<String> filters = [
      'scale=$width:$height:force_original_aspect_ratio=increase,crop=$width:$height',
    ];

    if (q.contains('black and white') || q.contains('b&w') || q.contains('noir') || q.contains('monochrome') || q.contains('grayscale')) {
      filters.add('hue=s=0,eq=contrast=1.22:brightness=0.02');
    } else if (q.contains('sunset') || q.contains('golden') || q.contains('warm') || q.contains('vintage') || q.contains('retro')) {
      filters.add('colorbalance=rs=0.14:gs=0.05:bs=-0.12:rm=0.10:bm=-0.10,eq=contrast=1.10:saturation=1.28:brightness=0.03');
    } else if (q.contains('neon') || q.contains('cyber') || q.contains('night') || q.contains('cool') || q.contains('blue')) {
      filters.add('colorbalance=rs=-0.08:gs=0.02:bs=0.18:rm=-0.06:bm=0.14,eq=contrast=1.20:saturation=1.35:brightness=-0.03');
    } else if (q.contains('pixar') || q.contains('cartoon') || q.contains('anime') || q.contains('3d') || q.contains('vibrant') || q.contains('pop')) {
      filters.add('eq=contrast=1.16:saturation=1.48:brightness=0.04,unsharp=5:5:1.2:5:5:0.0');
    } else if (q.contains('blur') || q.contains('soft') || q.contains('dreamy')) {
      filters.add('gblur=sigma=2.2,eq=saturation=1.15:brightness=0.03');
    } else if (q.contains('dark') || q.contains('moody') || q.contains('dramatic') || q.contains('cinematic') || q.contains('studio')) {
      filters.add('eq=contrast=1.24:brightness=-0.04:saturation=1.18,vignette=PI/4');
    } else if (q.contains('bright') || q.contains('light') || q.contains('enhance') || q.contains('sharp') || q.contains('clean') || q.contains('hd')) {
      filters.add('eq=contrast=1.12:brightness=0.06:saturation=1.22,unsharp=5:5:1.1:5:5:0.0');
    } else {
      // Default studio polish + slight vignette
      filters.add('eq=contrast=1.12:saturation=1.22:brightness=0.03,unsharp=5:5:0.9:5:5:0.0');
    }

    if (q.contains('flip') || q.contains('mirror')) {
      filters.add('hflip');
    }
    return filters.join(',');
  }

  /// Free Image Editing directly on the user's actual photo using on-device FFmpeg.
  Future<GeminiMediaResult> _editImageFree({
    required String prompt,
    required String sourceImagePath,
    required String aspectRatio,
    void Function(String status)? onStatus,
  }) async {
    onStatus?.call('Applying Free AI photo edit...');
    File srcFile;
    if (sourceImagePath.startsWith('http://') || sourceImagePath.startsWith('https://')) {
      final bytes = await _readMediaBytes(sourceImagePath);
      final saved = await _saveBytesToFile(bytes, 'jpg', prefix: 'src_img');
      srcFile = File(saved);
    } else {
      srcFile = File(sourceImagePath);
      if (!await srcFile.exists()) {
        throw const GeminiApiException('Attached photo file was not found.');
      }
    }

    final (w, h) = _dimensionsForAspectRatio(aspectRatio);
    final dir = await _mediaOutputDir();
    final outPath = '${dir.path}${Platform.pathSeparator}free_edit_img_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final vf = _ffmpegFilterForPrompt(prompt, width: w, height: h);

    final cmd = '-y -threads 2 -i "${srcFile.path}" -vf "$vf" -frames:v 1 -q:v 2 "$outPath"';
    final session = await FFmpegKit.execute(cmd);
    final rc = await session.getReturnCode();
    final outFile = File(outPath);

    if (rc == null || !rc.isValueSuccess() || !await outFile.exists() || await outFile.length() < 500) {
      throw const GeminiApiException(
        'Free photo edit could not process this image. For full generative edits (background swap / object removal), save a billing-enabled Gemini API key in Admin Panel.',
      );
    }

    return GeminiMediaResult(
      localFilePath: outPath,
      isVideo: false,
      mimeType: 'image/jpeg',
      assistantText: 'Edited your photo with Free AI Studio! (Tip: Add a billing-enabled Gemini API key in Admin Panel for generative background swaps & object removal.)',
      modelUsed: 'free-ai-photo-edit',
      aspectRatio: aspectRatio,
    );
  }

  /// Free Video Generation: animates attached photo (or freshly generated Free AI image) into a smooth HD MP4 reel.
  Future<GeminiMediaResult> _generateVideoFree({
    required String prompt,
    String? referenceImagePath,
    required String aspectRatio,
    required int durationSeconds,
    void Function(String status)? onStatus,
  }) async {
    String baseImagePath;
    if (referenceImagePath != null && referenceImagePath.isNotEmpty) {
      if (referenceImagePath.startsWith('http://') || referenceImagePath.startsWith('https://')) {
        final bytes = await _readMediaBytes(referenceImagePath);
        baseImagePath = await _saveBytesToFile(bytes, 'jpg', prefix: 'src_ref');
      } else {
        baseImagePath = referenceImagePath;
      }
    } else {
      onStatus?.call('Step 1/2: Generating base scene with Free AI...');
      final imgRes = await _generateImageFree(
        prompt: prompt,
        aspectRatio: aspectRatio,
        onStatus: onStatus,
      );
      baseImagePath = imgRes.localFilePath;
    }

    onStatus?.call('Step 2/2: Animating cinematic ${durationSeconds}s reel video...');
    final (w, h) = _dimensionsForAspectRatio(aspectRatio, forVideo: true);
    final int clampedSec = durationSeconds.clamp(3, 15);
    final int fps = 24;
    final int totalFrames = clampedSec * fps;
    final q = prompt.toLowerCase();

    // Smooth Ken Burns cinematic motion (zoom-in, zoom-out, or pan)
    final String zoomExpr = q.contains('zoom out')
        ? "if(lte(zoom,1.0),1.22,max(1.0,zoom-0.0012))"
        : "min(zoom+0.0012,1.22)";
    final String xExpr = q.contains('pan') || q.contains('orbit')
        ? "iw/2-(iw/zoom/2)+sin(on/20)*20"
        : "iw/2-(iw/zoom/2)";
    final String yExpr = "ih/2-(ih/zoom/2)";

    final dir = await _mediaOutputDir();
    final outPath = '${dir.path}${Platform.pathSeparator}free_vid_${DateTime.now().millisecondsSinceEpoch}.mp4';
    final styleGrade = _ffmpegFilterForPrompt(prompt, width: w, height: h);

    final vf =
        "$styleGrade,zoompan=z='$zoomExpr':x='$xExpr':y='$yExpr':d=$totalFrames:s=${w}x$h:fps=$fps,format=yuv420p";

    final cmd =
        '-y -threads 2 -loop 1 -i "$baseImagePath" -f lavfi -t $clampedSec -i anullsrc=r=44100:cl=stereo '
        '-map 0:v -map 1:a -t $clampedSec -vf "$vf" '
        '-c:v libx264 -preset ultrafast -crf 23 -c:a aac -b:a 128k -movflags +faststart "$outPath"';

    final session = await FFmpegKit.execute(cmd);
    final rc = await session.getReturnCode();
    final outFile = File(outPath);

    if (rc == null || !rc.isValueSuccess() || !await outFile.exists() || await outFile.length() < 2000) {
      throw const GeminiApiException('Failed to render Free AI animated video.');
    }

    return GeminiMediaResult(
      localFilePath: outPath,
      isVideo: true,
      mimeType: 'video/mp4',
      assistantText: 'Created ${clampedSec}s animated reel video with Free AI!',
      modelUsed: 'free-ai-video',
      aspectRatio: aspectRatio,
    );
  }

  /// Free Video Editing directly on the user's attached video clip via on-device FFmpeg.
  Future<GeminiMediaResult> _editVideoFree({
    required String prompt,
    required String sourceVideoPath,
    Duration? trimStart,
    Duration? trimEnd,
    required String aspectRatio,
    void Function(String status)? onStatus,
  }) async {
    onStatus?.call('Applying Free AI video edit...');
    final prepared = await _prepareVideoForUpload(
      sourceVideoPath,
      trimStart: trimStart,
      trimEnd: trimEnd,
      onStatus: onStatus,
    );

    final (w, h) = _dimensionsForAspectRatio(aspectRatio, forVideo: true);
    final q = prompt.toLowerCase();
    final List<String> vFilters = [_ffmpegFilterForPrompt(prompt, width: w, height: h)];
    String aFilter = 'aformat=sample_rates=44100:channel_layouts=stereo';

    if (q.contains('slow') || q.contains('slowmo')) {
      vFilters.add('setpts=1.6*PTS');
      aFilter = 'atempo=0.625,aformat=sample_rates=44100:channel_layouts=stereo';
    } else if (q.contains('fast') || q.contains('speed') || q.contains('timelapse')) {
      vFilters.add('setpts=0.6*PTS');
      aFilter = 'atempo=1.65,aformat=sample_rates=44100:channel_layouts=stereo';
    }

    final dir = await _mediaOutputDir();
    final outPath = '${dir.path}${Platform.pathSeparator}free_edit_vid_${DateTime.now().millisecondsSinceEpoch}.mp4';
    final vf = '${vFilters.join(',')},format=yuv420p';

    // Try with original audio track first
    var cmd =
        '-y -threads 2 -i "${prepared.path}" -t 15 -vf "$vf" -af "$aFilter" '
        '-c:v libx264 -preset ultrafast -crf 23 -c:a aac -b:a 128k -movflags +faststart "$outPath"';
    var session = await FFmpegKit.execute(cmd);
    var rc = await session.getReturnCode();

    // Fallback if source video has no audio track
    if (rc == null || !rc.isValueSuccess() || !File(outPath).existsSync() || File(outPath).lengthSync() < 2000) {
      cmd =
          '-y -threads 2 -i "${prepared.path}" -f lavfi -t 15 -i anullsrc=r=44100:cl=stereo '
          '-map 0:v -map 1:a -shortest -t 15 -vf "$vf" '
          '-c:v libx264 -preset ultrafast -crf 23 -c:a aac -b:a 128k -movflags +faststart "$outPath"';
      session = await FFmpegKit.execute(cmd);
      rc = await session.getReturnCode();
    }

    if (rc == null || !rc.isValueSuccess() || !File(outPath).existsSync() || File(outPath).lengthSync() < 2000) {
      throw const GeminiApiException('Free video edit could not process this clip.');
    }

    return GeminiMediaResult(
      localFilePath: outPath,
      isVideo: true,
      mimeType: 'video/mp4',
      assistantText: 'Edited your video with Free AI Studio!',
      modelUsed: 'free-ai-video-edit',
      aspectRatio: aspectRatio,
    );
  }
}

class _ExtractedMedia {
  final String? uri;
  final String? base64Data;
  final String? mimeType;
  final String? text;

  const _ExtractedMedia({
    this.uri,
    this.base64Data,
    this.mimeType,
    this.text,
  });
}
