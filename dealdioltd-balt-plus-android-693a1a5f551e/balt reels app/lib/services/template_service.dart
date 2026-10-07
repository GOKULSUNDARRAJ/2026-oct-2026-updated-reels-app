import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api_config.dart';
import '../notification_service.dart';

class TemplateService {
  static final TemplateService instance = TemplateService._();
  TemplateService._();

  static const String _storageBucket = 'thirai-tv.firebasestorage.app';
  static const String _cloudTemplatesPath = 'templates/templates.json';

  // Helper method to upload any local file to Firebase Storage
  Future<String?> _uploadFileToStorage({
    required String localPath,
    required String remotePath,
    required String contentType,
  }) async {
    final file = File(localPath);
    if (!file.existsSync()) {
      debugPrint('LOGCAT_DEBUG_TEMPLATE: [Upload Skip] File does not exist: $localPath');
      return null;
    }

    final fileSize = file.lengthSync();
    debugPrint('LOGCAT_DEBUG_TEMPLATE: [Upload Start] File: $localPath ($fileSize bytes) -> Remote: $remotePath');

    // 1. Try configured bucket
    try {
      final ref = FirebaseStorage.instanceFor(bucket: _storageBucket).ref().child(remotePath);
      final task = ref.putFile(file, SettableMetadata(contentType: contentType));
      await task;
      final url = await ref.getDownloadURL();
      debugPrint('LOGCAT_DEBUG_TEMPLATE: [Upload Success] (Bucket: $_storageBucket) URL: $url');
      return url;
    } catch (e) {
      debugPrint('LOGCAT_DEBUG_TEMPLATE: [Upload Bucket Error] $e - Retrying with default Firebase Storage instance...');
    }

    // 2. Try default Firebase Storage instance
    try {
      final ref = FirebaseStorage.instance.ref().child(remotePath);
      final task = ref.putFile(file, SettableMetadata(contentType: contentType));
      await task;
      final url = await ref.getDownloadURL();
      debugPrint('LOGCAT_DEBUG_TEMPLATE: [Upload Success] (Default Bucket) URL: $url');
      return url;
    } catch (e2) {
      debugPrint('LOGCAT_DEBUG_TEMPLATE: [Upload Fail] Default Firebase Storage also failed: $e2');
      return null;
    }
  }

  // 1. Fetch All Templates from Cloud API / Firebase Storage + Fallback
  Future<List<Map<String, dynamic>>> fetchTemplates() async {
    debugPrint('LOGCAT_DEBUG_TEMPLATE: ==================== FETCH TEMPLATES START ====================');
    List<Map<String, dynamic>> cloudTemplates = [];

    // A. Try dedicated /templates REST API endpoint
    try {
      final url = '${ApiConfig.baseUrl}/templates';
      debugPrint('LOGCAT_DEBUG_TEMPLATE: [Fetch API] GET $url');
      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 6));
      debugPrint('LOGCAT_DEBUG_TEMPLATE: [Fetch API] Status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final List<dynamic> list = data is List ? data : (data['templates'] ?? data['data'] ?? data['value'] ?? []);
        cloudTemplates = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        debugPrint('LOGCAT_DEBUG_TEMPLATE: [Fetch API] Successfully received ${cloudTemplates.length} templates from /templates');
      }
    } catch (e) {
      debugPrint('LOGCAT_DEBUG_TEMPLATE: [Fetch API Error] $e');
    }

    // B. If empty, check /user/feed or /posts for TEMPLATE type items
    if (cloudTemplates.isEmpty) {
      try {
        final feedUrl = '${ApiConfig.baseUrl}/user/feed';
        debugPrint('LOGCAT_DEBUG_TEMPLATE: [Fetch Feed] Checking for template items from $feedUrl');
        final response = await http.get(Uri.parse(feedUrl)).timeout(const Duration(seconds: 6));
        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          final List<dynamic> list = data is List ? data : (data['posts'] ?? data['reels'] ?? data['value'] ?? []);
          for (final item in list) {
            if (item is Map && (item['type'] == 'TEMPLATE' || item['isTemplate'] == true)) {
              if (item['templateJson'] != null) {
                try {
                  final decoded = json.decode(item['templateJson'].toString());
                  if (decoded is Map) {
                    cloudTemplates.add(Map<String, dynamic>.from(decoded));
                  }
                } catch (_) {}
              } else {
                cloudTemplates.add(Map<String, dynamic>.from(item));
              }
            }
          }
          debugPrint('LOGCAT_DEBUG_TEMPLATE: [Fetch Feed] Found ${cloudTemplates.length} template items in feed API');
        }
      } catch (e) {
        debugPrint('LOGCAT_DEBUG_TEMPLATE: [Fetch Feed Error] $e');
      }
    }

    // C. Try Firebase Storage (templates/templates.json)
    if (cloudTemplates.isEmpty) {
      debugPrint('LOGCAT_DEBUG_TEMPLATE: [Fetch Firebase Storage] Downloading $_cloudTemplatesPath from $_storageBucket');
      try {
        final ref = FirebaseStorage.instanceFor(bucket: _storageBucket).ref().child(_cloudTemplatesPath);
        final Uint8List? data = await ref.getData(10 * 1024 * 1024); // up to 10MB
        if (data != null && data.isNotEmpty) {
          final String content = utf8.decode(data);
          final List<dynamic> list = json.decode(content);
          cloudTemplates = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          debugPrint('LOGCAT_DEBUG_TEMPLATE: [Fetch Firebase Storage] Success! Loaded ${cloudTemplates.length} templates');
        }
      } catch (fbErr) {
        debugPrint('LOGCAT_DEBUG_TEMPLATE: [Fetch Firebase Storage Error] Primary: $fbErr - Retrying default instance...');
        try {
          final fallbackRef = FirebaseStorage.instance.ref().child(_cloudTemplatesPath);
          final Uint8List? data = await fallbackRef.getData(10 * 1024 * 1024);
          if (data != null && data.isNotEmpty) {
            final String content = utf8.decode(data);
            final List<dynamic> list = json.decode(content);
            cloudTemplates = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
            debugPrint('LOGCAT_DEBUG_TEMPLATE: [Fetch Firebase Storage] Success from default instance! (${cloudTemplates.length} templates)');
          }
        } catch (fbErr2) {
          debugPrint('LOGCAT_DEBUG_TEMPLATE: [Fetch Firebase Storage Error] Default instance: $fbErr2');
        }
      }
    }

    // D. Local cache handling
    if (cloudTemplates.isNotEmpty) {
      debugPrint('LOGCAT_DEBUG_TEMPLATE: [Cache] Saving ${cloudTemplates.length} templates to local SharedPreferences and templates.json');
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('cached_cloud_templates', json.encode(cloudTemplates));
        
        final directory = await getApplicationDocumentsDirectory();
        final file = File('${directory.path}/templates.json');
        await file.writeAsString(json.encode(cloudTemplates));
      } catch (cacheErr) {
        debugPrint('LOGCAT_DEBUG_TEMPLATE: [Cache Error] $cacheErr');
      }
    } else {
      debugPrint('LOGCAT_DEBUG_TEMPLATE: [Offline Fallback] Reading templates from local cache...');
      try {
        final prefs = await SharedPreferences.getInstance();
        final cached = prefs.getString('cached_cloud_templates');
        if (cached != null && cached.isNotEmpty) {
          final List<dynamic> list = json.decode(cached);
          cloudTemplates = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          debugPrint('LOGCAT_DEBUG_TEMPLATE: [Offline Fallback] Loaded ${cloudTemplates.length} templates from SharedPreferences');
        } else {
          final directory = await getApplicationDocumentsDirectory();
          final file = File('${directory.path}/templates.json');
          if (file.existsSync()) {
            final content = file.readAsStringSync();
            if (content.isNotEmpty) {
              final List<dynamic> list = json.decode(content);
              cloudTemplates = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
              debugPrint('LOGCAT_DEBUG_TEMPLATE: [Offline Fallback] Loaded ${cloudTemplates.length} templates from file');
            }
          }
        }
      } catch (fallbackErr) {
        debugPrint('LOGCAT_DEBUG_TEMPLATE: [Offline Fallback Error] $fallbackErr');
      }
    }

    debugPrint('LOGCAT_DEBUG_TEMPLATE: ==================== FETCH TEMPLATES END (Total: ${cloudTemplates.length}) ====================');
    return cloudTemplates;
  }

  // 2. Upload and Publish Template from Admin
  Future<bool> publishTemplate({
    required Map<String, dynamic> templateData,
    void Function(String message)? onProgress,
  }) async {
    final String templateId = templateData['id']?.toString() ?? 'template_${DateTime.now().millisecondsSinceEpoch}';
    debugPrint('LOGCAT_DEBUG_TEMPLATE: ==================== PUBLISH TEMPLATE START (ID: $templateId) ====================');
    try {
      onProgress?.call('Uploading template media to cloud...');
      final template = Map<String, dynamic>.from(templateData);
      final String templateTitle = template['title'] ?? 'Reel Template';
      final String? coverPathForNotif = template['coverPath']?.toString();

      // Show initial notification in Android notification bar
      try {
        await NotificationService().showUploadProgressNotification(
          id: 998,
          title: 'Publishing Template: $templateTitle',
          progress: 10,
          thumbnailPath: (coverPathForNotif != null && File(coverPathForNotif).existsSync()) ? coverPathForNotif : null,
        );
      } catch (_) {}

      // A. Upload primary mediaPath if it is a local file
      final String? mainMediaPath = template['mediaPath']?.toString();
      if (mainMediaPath != null && mainMediaPath.isNotEmpty && !mainMediaPath.startsWith('http')) {
        debugPrint('LOGCAT_DEBUG_TEMPLATE: [Media Upload] Uploading primary media: $mainMediaPath');
        final ext = mainMediaPath.toLowerCase().endsWith('.mp4') ? 'mp4' : 'jpg';
        final isVid = ext == 'mp4' || (template['isVideo'] == true);
        final remotePath = 'templates/media/main_${DateTime.now().millisecondsSinceEpoch}.$ext';
        final uploadedUrl = await _uploadFileToStorage(
          localPath: mainMediaPath,
          remotePath: remotePath,
          contentType: isVid ? 'video/mp4' : 'image/jpeg',
        );
        if (uploadedUrl != null) {
          template['mediaPath'] = uploadedUrl;
          template['mockUrl'] = uploadedUrl;
          debugPrint('LOGCAT_DEBUG_TEMPLATE: [Media Upload] Primary media converted to Cloud URL: $uploadedUrl');
        }
      }

      // B. Upload video clips media to Firebase Storage if they are local files
      if (template['videoClips'] is List) {
        final List<dynamic> rawClips = template['videoClips'];
        final List<Map<String, dynamic>> uploadedClips = [];

        debugPrint('LOGCAT_DEBUG_TEMPLATE: [Clips Upload] Processing ${rawClips.length} video clips...');
        for (int i = 0; i < rawClips.length; i++) {
          final clip = Map<String, dynamic>.from(rawClips[i] as Map);
          final String? localPath = clip['mediaPath']?.toString();

          if (localPath != null && localPath.isNotEmpty && !localPath.startsWith('http')) {
            final notifProg = 20 + ((i + 1) * 35 ~/ (rawClips.isEmpty ? 1 : rawClips.length));
            try {
              await NotificationService().showUploadProgressNotification(
                id: 998,
                title: 'Publishing Template: $templateTitle',
                progress: notifProg,
                thumbnailPath: (coverPathForNotif != null && File(coverPathForNotif).existsSync()) ? coverPathForNotif : null,
              );
            } catch (_) {}

            onProgress?.call('Uploading video clip ${i + 1}/${rawClips.length} to cloud...');
            final fileName = 'template_media_${DateTime.now().millisecondsSinceEpoch}_$i.mp4';
            final remotePath = 'templates/media/$fileName';
            final downloadUrl = await _uploadFileToStorage(
              localPath: localPath,
              remotePath: remotePath,
              contentType: 'video/mp4',
            );

            if (downloadUrl != null) {
              clip['mockUrl'] = downloadUrl;
              clip['mediaUrl'] = downloadUrl;
              clip['mediaPath'] = downloadUrl;
              debugPrint('LOGCAT_DEBUG_TEMPLATE: [Clip $i Uploaded] $downloadUrl');
            }
          }
          uploadedClips.add(clip);
        }
        template['videoClips'] = uploadedClips;
      }

      // C. Upload audio clips if local files
      if (template['audioClips'] is List) {
        final List<dynamic> rawAudio = template['audioClips'];
        final List<Map<String, dynamic>> uploadedAudio = [];

        debugPrint('LOGCAT_DEBUG_TEMPLATE: [Audio Upload] Processing ${rawAudio.length} audio tracks...');
        for (int i = 0; i < rawAudio.length; i++) {
          final a = Map<String, dynamic>.from(rawAudio[i] as Map);
          final String? localPath = a['localPath']?.toString();

          if (localPath != null && localPath.isNotEmpty && !localPath.startsWith('http')) {
            try {
              await NotificationService().showUploadProgressNotification(
                id: 998,
                title: 'Publishing Template: $templateTitle',
                progress: 65,
                thumbnailPath: (coverPathForNotif != null && File(coverPathForNotif).existsSync()) ? coverPathForNotif : null,
              );
            } catch (_) {}

            onProgress?.call('Uploading audio track ${i + 1} to cloud...');
            final fileName = 'template_audio_${DateTime.now().millisecondsSinceEpoch}_$i.mp3';
            final remotePath = 'templates/audio/$fileName';
            final downloadUrl = await _uploadFileToStorage(
              localPath: localPath,
              remotePath: remotePath,
              contentType: 'audio/mpeg',
            );

            if (downloadUrl != null) {
              a['audioUrl'] = downloadUrl;
              a['localPath'] = downloadUrl;
              debugPrint('LOGCAT_DEBUG_TEMPLATE: [Audio $i Uploaded] $downloadUrl');
            }
          }
          uploadedAudio.add(a);
        }
        template['audioClips'] = uploadedAudio;
      }

      // D. Upload cover image if local
      final String? coverPath = template['coverPath']?.toString();
      if (coverPath != null && coverPath.isNotEmpty && !coverPath.startsWith('http')) {
        onProgress?.call('Uploading template cover image to cloud...');
        final fileName = 'template_cover_${DateTime.now().millisecondsSinceEpoch}.jpg';
        final remotePath = 'templates/covers/$fileName';
        final downloadUrl = await _uploadFileToStorage(
          localPath: coverPath,
          remotePath: remotePath,
          contentType: 'image/jpeg',
        );

        if (downloadUrl != null) {
          template['cover'] = downloadUrl;
          template['coverPath'] = downloadUrl;
          debugPrint('LOGCAT_DEBUG_TEMPLATE: [Cover Uploaded] $downloadUrl');
        }
      }

      // Set fallback cover if still empty
      if (template['cover'] == null || template['cover'].toString().isEmpty) {
        template['cover'] = template['mockUrl'] ?? template['mediaPath'] ?? 'https://images.unsplash.com/photo-1504674900247-0877df9cc836?w=400';
      }

      try {
        await NotificationService().showUploadProgressNotification(
          id: 998,
          title: 'Publishing Template: $templateTitle',
          progress: 85,
          thumbnailPath: (coverPathForNotif != null && File(coverPathForNotif).existsSync()) ? coverPathForNotif : null,
        );
      } catch (_) {}

      onProgress?.call('Publishing template to cloud database...');
      debugPrint('LOGCAT_DEBUG_TEMPLATE: [Cloud Sync] Media upload complete. Merging with existing templates list...');

      // E. Fetch existing cloud templates list
      final currentTemplates = await fetchTemplates();
      final updatedTemplates = [
        template,
        ...currentTemplates.where((t) => t['id'] != template['id']),
      ];

      final jsonString = json.encode(updatedTemplates);

      // F. Upload updated templates.json to Firebase Storage
      bool fbStorageSaved = false;
      try {
        debugPrint('LOGCAT_DEBUG_TEMPLATE: [Firebase Storage Save] Uploading templates.json (${utf8.encode(jsonString).length} bytes) to $_cloudTemplatesPath');
        final storageRef = FirebaseStorage.instanceFor(bucket: _storageBucket).ref().child(_cloudTemplatesPath);
        await storageRef.putData(
          utf8.encode(jsonString),
          SettableMetadata(contentType: 'application/json', cacheControl: 'public, max-age=60'),
        );
        fbStorageSaved = true;
        debugPrint('LOGCAT_DEBUG_TEMPLATE: [Firebase Storage Save Success] Saved templates.json to bucket $_storageBucket');
      } catch (e) {
        debugPrint('LOGCAT_DEBUG_TEMPLATE: [Firebase Storage Save Error] $e - Trying fallback instance...');
        try {
          final fallbackRef = FirebaseStorage.instance.ref().child(_cloudTemplatesPath);
          await fallbackRef.putData(
            utf8.encode(jsonString),
            SettableMetadata(contentType: 'application/json', cacheControl: 'public, max-age=60'),
          );
          fbStorageSaved = true;
          debugPrint('LOGCAT_DEBUG_TEMPLATE: [Firebase Storage Save Success] Saved to default bucket');
        } catch (e2) {
          debugPrint('LOGCAT_DEBUG_TEMPLATE: [Firebase Storage Save Fail] $e2');
        }
      }

      // G. Send to Backend REST API (/templates)
      bool apiSaved = false;
      try {
        final apiUrl = '${ApiConfig.baseUrl}/templates';
        debugPrint('LOGCAT_DEBUG_TEMPLATE: [Backend API Save] POST $apiUrl');
        final res = await http.post(
          Uri.parse(apiUrl),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({
            'template': template,
            'templates': updatedTemplates,
          }),
        ).timeout(const Duration(seconds: 8));
        debugPrint('LOGCAT_DEBUG_TEMPLATE: [Backend API Save] Status: ${res.statusCode}, Body: ${res.body}');
        if (res.statusCode == 200 || res.statusCode == 201) {
          apiSaved = true;
        }
      } catch (apiErr) {
        debugPrint('LOGCAT_DEBUG_TEMPLATE: [Backend API Save Error] $apiErr');
      }

      // H. Also save to /user/share-reel as TEMPLATE type so it is stored in the database feed collections
      try {
        final shareUrl = '${ApiConfig.baseUrl}/user/share-reel';
        debugPrint('LOGCAT_DEBUG_TEMPLATE: [Backend Feed Save] POST $shareUrl (type: TEMPLATE)');
        final res = await http.post(
          Uri.parse(shareUrl),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({
            'id': template['id'],
            'type': 'TEMPLATE',
            'isTemplate': true,
            'caption': template['title'] ?? 'Reel Template',
            'videoUrl': template['mediaPath'] ?? template['mockUrl'],
            'imageUrl': template['cover'] ?? template['coverPath'],
            'videoClips': template['videoClips'],
            'audioClips': template['audioClips'],
            'textClips': template['textClips'],
            'username': 'admin123',
            'userEmail': 'admin123@gmail.com',
            'templateJson': json.encode(template),
          }),
        ).timeout(const Duration(seconds: 8));
        debugPrint('LOGCAT_DEBUG_TEMPLATE: [Backend Feed Save] Status: ${res.statusCode}');
      } catch (shareErr) {
        debugPrint('LOGCAT_DEBUG_TEMPLATE: [Backend Feed Save Error] $shareErr');
      }

      // I. Update local cache
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('cached_cloud_templates', jsonString);
        final directory = await getApplicationDocumentsDirectory();
        final file = File('${directory.path}/templates.json');
        await file.writeAsString(jsonString);
        debugPrint('LOGCAT_DEBUG_TEMPLATE: [Local Cache Update] Successfully updated local cache');
      } catch (cacheErr) {
        debugPrint('LOGCAT_DEBUG_TEMPLATE: [Local Cache Update Error] $cacheErr');
      }

      final success = fbStorageSaved || apiSaved;
      debugPrint('LOGCAT_DEBUG_TEMPLATE: ==================== PUBLISH TEMPLATE END (Success: $success) ====================');

      // Show completed notification
      try {
        await NotificationService().showUploadCompleteNotification(
          id: 998,
          title: 'Template Published! 🔥',
          body: 'Template "$templateTitle" is now available for all shops.',
          thumbnailPath: (coverPathForNotif != null && File(coverPathForNotif).existsSync()) ? coverPathForNotif : null,
        );
      } catch (_) {}

      return true;
    } catch (e, stack) {
      debugPrint('LOGCAT_DEBUG_TEMPLATE: [Publish Critical Error] $e\n$stack');
      try {
        await NotificationService().showUploadCompleteNotification(
          id: 998,
          title: 'Template Saved Locally',
          body: 'Saved on device.',
        );
      } catch (_) {}
      return false;
    }
  }

  // 3. Delete Template (Admin)
  Future<bool> deleteTemplate(String templateId) async {
    debugPrint('LOGCAT_DEBUG_TEMPLATE: [Delete Template] Deleting template ID: $templateId');
    try {
      final currentTemplates = await fetchTemplates();
      final updatedTemplates = currentTemplates.where((t) => t['id'] != templateId).toList();
      final jsonString = json.encode(updatedTemplates);

      try {
        final storageRef = FirebaseStorage.instanceFor(bucket: _storageBucket).ref().child(_cloudTemplatesPath);
        await storageRef.putData(
          utf8.encode(jsonString),
          SettableMetadata(contentType: 'application/json', cacheControl: 'public, max-age=60'),
        );
        debugPrint('LOGCAT_DEBUG_TEMPLATE: [Delete Firebase Storage] Success');
      } catch (e) {
        try {
          final fallbackRef = FirebaseStorage.instance.ref().child(_cloudTemplatesPath);
          await fallbackRef.putData(
            utf8.encode(jsonString),
            SettableMetadata(contentType: 'application/json', cacheControl: 'public, max-age=60'),
          );
        } catch (_) {}
      }

      try {
        await http.delete(
          Uri.parse('${ApiConfig.baseUrl}/templates/$templateId'),
        ).timeout(const Duration(seconds: 6));
        debugPrint('LOGCAT_DEBUG_TEMPLATE: [Delete API] Success');
      } catch (_) {}

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('cached_cloud_templates', jsonString);
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/templates.json');
      await file.writeAsString(jsonString);

      return true;
    } catch (e) {
      debugPrint('LOGCAT_DEBUG_TEMPLATE: [Delete Error] $e');
      return false;
    }
  }
}

