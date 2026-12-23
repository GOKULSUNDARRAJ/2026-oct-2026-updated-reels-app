import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'api_config.dart';
import 'edit_post_screen.dart';
import 'home_screen.dart';
import 'widgets/deal_creation_bottom_sheet.dart';
import 'screens/location_picker_screen.dart';

part 'publish_post_deal_modal_part.dart';

class PublishPostScreen extends StatefulWidget {
  final String? mediaPath;
  final List<String>? initialImages;
  final String? mockUrl;
  final String? musicName;
  final String? musicUrl;
  final String? filterName;
  final String? draftId;
  final String? initialCaption;
  final String? initialLocation;
  final bool initialIsDealEnabled;
  final Map<String, dynamic>? initialDeal;

  const PublishPostScreen({
    super.key,
    this.mediaPath,
    this.initialImages,
    this.mockUrl,
    this.musicName,
    this.musicUrl,
    this.filterName,
    this.draftId,
    this.initialCaption,
    this.initialLocation,
    this.initialIsDealEnabled = false,
    this.initialDeal,
  });

  @override
  State<PublishPostScreen> createState() => _PublishPostScreenState();
}

class _PublishPostScreenState extends State<PublishPostScreen> {
  static const int _maxImages = 10;
  static const Color _primaryBlue = Color(0xFF007AFF);
  static const Color _scaffoldBg = Color(0xFFF6F7F9);
  static const Color _borderColor = Color(0xFFE2E8F0);

  final ImagePicker _picker = ImagePicker();
  late final PageController _pageController;
  late final TextEditingController _captionController;
  final FocusNode _captionFocusNode = FocusNode();

  final List<String> _images = <String>[];
  int _currentIndex = 0;

  String? _selectedLocation;
  bool _isDealEnabled = false;
  Map<String, dynamic>? _selectedDeal;
  bool _allowComments = true;
  bool _allowLikes = true;
  bool _allowSharing = true;
  bool _isUploading = false;
  double _uploadProgress = 0.0;

  List<String> _suggestedLocations = <String>[];
  bool _isLoadingLocations = true;

  Future<void> _loadDynamicLocations() async {
    try {
      final list = await loadDynamicLocationSuggestions(
        currentSelected: _selectedLocation,
      );
      if (!mounted) return;
      setState(() {
        _suggestedLocations = list;
        _isLoadingLocations = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingLocations = false;
        });
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _captionController = TextEditingController(text: widget.initialCaption ?? '');

    if (widget.initialImages != null && widget.initialImages!.isNotEmpty) {
      for (final img in widget.initialImages!) {
        final trimmed = img.trim();
        if (trimmed.isNotEmpty && _images.length < _maxImages) {
          _images.add(trimmed);
        }
      }
    } else if (widget.mediaPath != null && widget.mediaPath!.trim().isNotEmpty) {
      _images.add(widget.mediaPath!.trim());
    } else if (widget.mockUrl != null && widget.mockUrl!.trim().isNotEmpty) {
      _images.add(widget.mockUrl!.trim());
    }

    _selectedLocation = widget.initialLocation;
    _isDealEnabled = widget.initialIsDealEnabled || widget.initialDeal != null;
    if (widget.initialDeal != null) {
      _selectedDeal = Map<String, dynamic>.from(widget.initialDeal!);
    }
    _loadDynamicLocations();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _captionController.dispose();
    _captionFocusNode.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    if (_isUploading) return;
    final int remaining = _maxImages - _images.length;
    if (remaining <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Maximum 10 images allowed.')),
      );
      return;
    }

    try {
      List<XFile> picked = <XFile>[];
      if (remaining == 1) {
        final XFile? single = await _picker.pickImage(
          source: ImageSource.gallery,
          imageQuality: 80,
          maxWidth: 1440,
        );
        if (single != null) {
          picked = <XFile>[single];
        }
      } else {
        picked = await _picker.pickMultiImage(
          imageQuality: 80,
          maxWidth: 1440,
          limit: remaining,
        );
      }

      if (picked.isEmpty || !mounted) return;

      final List<String> newPaths = picked
          .take(remaining)
          .map((x) => x.path)
          .where((p) => p.isNotEmpty)
          .toList();

      if (newPaths.isEmpty) return;

      for (final String rawPath in newPaths) {
        if (!mounted || _images.length >= _maxImages) break;
        final String? editedPath = await Navigator.of(context).push<String>(
          MaterialPageRoute(
            builder: (context) => EditPostScreen(
              mediaPath: rawPath,
              returnEditedResult: true,
            ),
          ),
        );
        if (editedPath != null && editedPath.isNotEmpty && mounted) {
          setState(() {
            _images.add(editedPath);
            _currentIndex = _images.length - 1;
          });
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_pageController.hasClients) {
              _pageController.animateToPage(
                _currentIndex,
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeInOut,
              );
            }
          });
        }
      }
    } catch (e) {
      debugPrint('Error picking images: $e');
    }
  }

  void _deleteCurrentImage() {
    if (_isUploading || _images.isEmpty) return;
    if (_images.length == 1) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _images.removeAt(_currentIndex);
      _currentIndex = _currentIndex.clamp(0, _images.length - 1);
    });
    if (_images.isNotEmpty && _pageController.hasClients) {
      _pageController.jumpToPage(_currentIndex);
    }
  }

  void _onReorderThumbnails(int oldIndex, int newIndex) {
    if (_isUploading || _images.length <= 1) return;
    setState(() {
      if (newIndex > oldIndex) {
        newIndex -= 1;
      }
      final String movedItem = _images.removeAt(oldIndex);
      _images.insert(newIndex, movedItem);

      if (_currentIndex == oldIndex) {
        _currentIndex = newIndex;
      } else if (oldIndex < _currentIndex && newIndex >= _currentIndex) {
        _currentIndex -= 1;
      } else if (oldIndex > _currentIndex && newIndex <= _currentIndex) {
        _currentIndex += 1;
      }
      _currentIndex = _currentIndex.clamp(0, _images.length - 1);
    });

    if (_pageController.hasClients) {
      _pageController.jumpToPage(_currentIndex);
    }
  }

  void _onTapThumbnail(int index) {
    if (index < 0 || index >= _images.length) return;
    setState(() {
      _currentIndex = index;
    });
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeInOut,
      );
    }
  }

  void _appendHashtag() {
    final String text = _captionController.text;
    final String prefix =
        (text.isNotEmpty && !text.endsWith(' ') && !text.endsWith('\n')) ? ' #' : '#';
    if ((text.length + prefix.length) > 2200) return;
    final String updated = '$text$prefix';
    _captionController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: updated.length),
    );
    _captionFocusNode.requestFocus();
  }

  Future<void> _openLocationSheet() async {
    if (_isUploading) return;
    final picked = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => BaltMapLocationPickerScreen(
          initialCity: _selectedLocation ?? '',
        ),
      ),
    );
    if (!mounted) return;
    if (picked != null && picked.trim().isNotEmpty) {
      final clean = picked.trim();
      setState(() {
        _selectedLocation = clean;
        _suggestedLocations.removeWhere(
          (e) => e.toLowerCase() == clean.toLowerCase(),
        );
        _suggestedLocations.insert(0, clean);
      });
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('last_selected_publish_location', clean);
      } catch (_) {}
    }
  }

  Future<Uint8List> _compressImageBytes(String path) async {
    final String cleanPath =
        path.startsWith('file://') ? path.replaceFirst('file://', '') : path;
    if (cleanPath.startsWith('http')) {
      final response =
          await http.get(Uri.parse(cleanPath)).timeout(const Duration(seconds: 30));
      return response.bodyBytes;
    }

    final File originalFile = File(cleanPath);
    if (!originalFile.existsSync()) {
      throw Exception('Image file not found: $cleanPath');
    }

    try {
      final Directory tempDir = await getTemporaryDirectory();
      final String outPath =
          '${tempDir.path}/post_cmp_${DateTime.now().microsecondsSinceEpoch}.jpg';
      final String cmd =
          '-y -i "$cleanPath" -vf "scale=\'min(1440,iw)\':-2" -q:v 4 "$outPath"';
      final session = await FFmpegKit.execute(cmd);
      final returnCode = await session.getReturnCode();
      final File compressedFile = File(outPath);
      if (returnCode != null &&
          returnCode.isValueSuccess() &&
          compressedFile.existsSync() &&
          compressedFile.lengthSync() > 0) {
        final Uint8List bytes = await compressedFile.readAsBytes();
        try {
          await compressedFile.delete();
        } catch (_) {}
        return bytes;
      }
    } catch (e) {
      debugPrint('FFmpeg compression fallback to original file: $e');
    }

    return originalFile.readAsBytes();
  }

  Future<String> _uploadSingleImage(String imagePath, int index) async {
    if (imagePath.startsWith('http')) {
      return imagePath;
    }
    final Uint8List bytes = await _compressImageBytes(imagePath);
    final String fileName =
        'post_${DateTime.now().millisecondsSinceEpoch}_$index.jpg';
    final Uri uploadUrl = Uri.parse('${ApiConfig.baseUrl}/user/upload-media');

    final response = await http
        .post(
          uploadUrl,
          headers: <String, String>{
            'Content-Type': 'application/octet-stream',
            'x-file-name': fileName,
          },
          body: bytes,
        )
        .timeout(const Duration(minutes: 2));

    if (response.statusCode == 200 || response.statusCode == 201) {
      final Map<String, dynamic> data =
          jsonDecode(response.body) as Map<String, dynamic>;
      final String? uploadedUrl = data['url']?.toString();
      if (uploadedUrl != null && uploadedUrl.isNotEmpty) {
        return uploadedUrl;
      }
    }
    throw Exception('Upload failed (${response.statusCode})');
  }

  Future<void> _onSaveDraft() async {
    if (_images.isEmpty || _isUploading) return;
    try {
      final Directory dir = await getApplicationDocumentsDirectory();
      final File file = File('${dir.path}/drafts.json');
      List<dynamic> drafts = <dynamic>[];
      if (await file.exists()) {
        final String content = await file.readAsString();
        if (content.trim().isNotEmpty) {
          drafts = jsonDecode(content) as List<dynamic>;
        }
      }

      final Map<String, dynamic> draftData = <String, dynamic>{
        'id': widget.draftId ?? DateTime.now().millisecondsSinceEpoch.toString(),
        'mediaPath': _images.first,
        'imagePaths': List<String>.from(_images),
        'isVideo': false,
        'isPostMode': true,
        'caption': _captionController.text,
        'selectedLocation': _selectedLocation,
        'isDealEnabled': _isDealEnabled,
        'selectedDeal': _selectedDeal,
        'allowComments': _allowComments,
        'allowLikes': _allowLikes,
        'allowSharing': _allowSharing,
        'musicName': widget.musicName,
        'musicUrl': widget.musicUrl,
        'filterName': widget.filterName,
        'dateCreated': DateTime.now().toIso8601String(),
      };

      if (widget.draftId != null) {
        final int idx = drafts.indexWhere((d) => d['id'] == widget.draftId);
        if (idx != -1) {
          drafts[idx] = draftData;
        } else {
          drafts.insert(0, draftData);
        }
      } else {
        drafts.insert(0, draftData);
      }

      await file.writeAsString(jsonEncode(drafts));

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Draft saved successfully!'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to save draft: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  Future<void> _onShare() async {
    if (_images.isEmpty || _isUploading) return;

    setState(() {
      _isUploading = true;
      _uploadProgress = 0.05;
    });

    try {
      final List<String> uploadedUrls = <String>[];
      for (int i = 0; i < _images.length; i++) {
        final String url = await _uploadSingleImage(_images[i], i);
        uploadedUrls.add(url);
        if (mounted) {
          setState(() {
            _uploadProgress = ((i + 1) / (_images.length + 1)).clamp(0.1, 0.9);
          });
        }
      }

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String username =
          prefs.getString('userName') ?? prefs.getString('username') ?? 'User';
      final String userPhoto = prefs.getString('userPhoto') ??
          'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=200&auto=format&fit=crop&q=60';
      final int? myUserId = prefs.getInt('userId');
      final String locationToSend =
          (_selectedLocation != null && _selectedLocation!.trim().isNotEmpty)
              ? _selectedLocation!.trim()
              : (prefs.getString('userLocation') ??
                  prefs.getString('shopLocation') ??
                  '1.2 miles away');

      String finalCaption = _captionController.text.trim();
      Map<String, dynamic>? dealToSend;
      if (_isDealEnabled) {
        dealToSend = Map<String, dynamic>.from(
          _selectedDeal ??
              <String, dynamic>{
                'title': finalCaption.isNotEmpty ? finalCaption : 'Special Deal',
                'description': finalCaption,
                'discount': '20% OFF',
                'originalPrice': '£17.99',
                'offerPrice': '£13.99',
                'price': '£13.99',
                'dealSwipeLimit': 1,
                'maxSwipes': 1,
                'dealExpiry': DateTime.now().add(const Duration(days: 7)).toIso8601String(),
                'dealExpiryDateTime': DateTime.now().add(const Duration(days: 7)).toIso8601String(),
              },
        );
        dealToSend['hasDeal'] = true;
        dealToSend['isPost'] = true;
        dealToSend['imageUrls'] = uploadedUrls;
        finalCaption = '$finalCaption||DEAL_DATA:${jsonEncode(dealToSend)}||';
      } else {
        final Map<String, dynamic> postMeta = <String, dynamic>{
          'hasDeal': false,
          'isPost': true,
          'imageUrls': uploadedUrls,
        };
        finalCaption = '$finalCaption||DEAL_DATA:${jsonEncode(postMeta)}||';
      }

      final List<Map<String, dynamic>> imageClips = uploadedUrls
          .map((u) => <String, dynamic>{
                'mediaPath': u,
                'imageUrl': u,
                'isVideo': false,
              })
          .toList();

      final Map<String, dynamic> requestBody = <String, dynamic>{
        'username': username,
        'userId': myUserId,
        'userPhoto': userPhoto,
        'videoUrl': null,
        'imageUrl': uploadedUrls.first,
        'imageUrls': uploadedUrls,
        'images': uploadedUrls,
        'videoClips': imageClips,
        'caption': finalCaption,
        'location': locationToSend,
        'isDealEnabled': _isDealEnabled,
        'type': 'POST',
        'musicName': widget.musicName ?? 'Original Audio',
        'audioUrl': widget.musicUrl ?? '',
        'filterName': widget.filterName ?? 'Normal',
        'comments_disabled': !_allowComments,
        'likes_disabled': !_allowLikes,
        'shares_disabled': !_allowSharing,
        'dealTitle': (_isDealEnabled && dealToSend != null) ? dealToSend['title'] : null,
        'dealDescription':
            (_isDealEnabled && dealToSend != null) ? dealToSend['description'] : null,
        'discount': (_isDealEnabled && dealToSend != null) ? dealToSend['discount'] : null,
        'originalPrice':
            (_isDealEnabled && dealToSend != null) ? dealToSend['originalPrice'] : null,
        'offerPrice': (_isDealEnabled && dealToSend != null)
            ? (dealToSend['offerPrice'] ?? dealToSend['price'])
            : null,
        'dealPrice': (_isDealEnabled && dealToSend != null)
            ? (dealToSend['offerPrice'] ?? dealToSend['price'])
            : null,
        'dealSwipeLimit': (_isDealEnabled && dealToSend != null)
            ? (dealToSend['dealSwipeLimit'] ?? dealToSend['maxSwipes'] ?? 1)
            : null,
        'maxSwipes': (_isDealEnabled && dealToSend != null)
            ? (dealToSend['maxSwipes'] ?? dealToSend['dealSwipeLimit'] ?? 1)
            : null,
        'dealExpiry':
            (_isDealEnabled && dealToSend != null) ? dealToSend['dealExpiry'] : null,
        'dealExpiryDateTime': (_isDealEnabled && dealToSend != null)
            ? (dealToSend['dealExpiryDateTime'] ?? dealToSend['dealExpiry'])
            : null,
        'buyProduct':
            (_isDealEnabled && dealToSend != null) ? dealToSend['buyProduct'] : null,
        'getProduct':
            (_isDealEnabled && dealToSend != null) ? dealToSend['getProduct'] : null,
      };

      final response = await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/user/share-reel'),
            headers: const <String, String>{'Content-Type': 'application/json'},
            body: jsonEncode(requestBody),
          )
          .timeout(const Duration(seconds: 30));

      String postId = DateTime.now().millisecondsSinceEpoch.toString();
      if (response.statusCode == 200 || response.statusCode == 201) {
        try {
          final Map<String, dynamic> respData =
              jsonDecode(response.body) as Map<String, dynamic>;
          final dynamic serverId =
              respData['id'] ?? respData['reelId'] ?? respData['post']?['id'];
          if (serverId != null) {
            postId = serverId.toString();
          }
        } catch (_) {}
      } else {
        throw Exception('Failed to share post (${response.statusCode})');
      }

      if (widget.draftId != null) {
        try {
          final Directory dir = await getApplicationDocumentsDirectory();
          final File draftFile = File('${dir.path}/drafts.json');
          if (await draftFile.exists()) {
            final List<dynamic> drafts =
                jsonDecode(await draftFile.readAsString()) as List<dynamic>;
            drafts.removeWhere((d) => d['id'] == widget.draftId);
            await draftFile.writeAsString(jsonEncode(drafts));
          }
        } catch (_) {}
      }

      final Map<String, dynamic> newFeedPost = <String, dynamic>{
        'id': postId,
        'serverId': postId,
        'type': 'POST',
        'username': username,
        'userId': myUserId,
        'userPhoto': userPhoto,
        'location': locationToSend,
        'imageUrl': uploadedUrls.first,
        'imageUrls': uploadedUrls,
        'images': uploadedUrls,
        'localImagePath': _images.first,
        'localImagePaths': List<String>.from(_images),
        'videoUrl': '',
        'videoClips': imageClips,
        'caption': finalCaption,
        'likes': '0',
        'comments': '0',
        'shares': '0',
        'isLiked': false,
        'isSaved': false,
        'comments_disabled': !_allowComments,
        'likes_disabled': !_allowLikes,
        'shares_disabled': !_allowSharing,
        'isDealEnabled': _isDealEnabled,
        'dealTitle': (_isDealEnabled && dealToSend != null) ? dealToSend['title'] : null,
        'dealDescription':
            (_isDealEnabled && dealToSend != null) ? dealToSend['description'] : null,
        'discount': (_isDealEnabled && dealToSend != null) ? dealToSend['discount'] : null,
        'originalPrice':
            (_isDealEnabled && dealToSend != null) ? dealToSend['originalPrice'] : null,
        'offerPrice': (_isDealEnabled && dealToSend != null)
            ? (dealToSend['offerPrice'] ?? dealToSend['price'])
            : null,
        'dealPrice': (_isDealEnabled && dealToSend != null)
            ? (dealToSend['offerPrice'] ?? dealToSend['price'])
            : null,
        'dealExpiry':
            (_isDealEnabled && dealToSend != null) ? dealToSend['dealExpiry'] : null,
        'dealExpiryDateTime': (_isDealEnabled && dealToSend != null)
            ? (dealToSend['dealExpiryDateTime'] ?? dealToSend['dealExpiry'])
            : null,
        'dealSwipeLimit': (_isDealEnabled && dealToSend != null)
            ? (dealToSend['dealSwipeLimit'] ?? dealToSend['maxSwipes'] ?? 1)
            : null,
        'maxSwipes': (_isDealEnabled && dealToSend != null)
            ? (dealToSend['maxSwipes'] ?? dealToSend['dealSwipeLimit'] ?? 1)
            : null,
        'buyProduct':
            (_isDealEnabled && dealToSend != null) ? dealToSend['buyProduct'] : null,
        'getProduct':
            (_isDealEnabled && dealToSend != null) ? dealToSend['getProduct'] : null,
        'createdAt': DateTime.now().toIso8601String(),
      };

      final List<String> savedList =
          prefs.getStringList('local_shared_reels') ?? <String>[];
      savedList.insert(0, jsonEncode(newFeedPost));
      await prefs.setStringList('local_shared_reels', savedList);

      HomeScreen.newPostNotifier.value = newFeedPost;

      if (!mounted) return;
      setState(() {
        _uploadProgress = 1.0;
        _isUploading = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Post shared successfully!'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isUploading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error sharing post: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  Widget _buildQuickChip(String label, IconData icon, {required VoidCallback onTap}) {
    return GestureDetector(
      onTap: _isUploading ? null : onTap,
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
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14),
          onTap: _isUploading ? null : onTap,
          leading: Icon(icon, color: const Color(0xFF0F172A), size: 22),
          title: Text(
            title,
            style: const TextStyle(
              color: Color(0xFF0F172A),
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          trailing: const Icon(Icons.chevron_right, color: Color(0xFF64748B), size: 22),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _scaffoldBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF0F172A)),
          onPressed: _isUploading ? null : () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'New post',
          style: TextStyle(
            color: Color(0xFF0F172A),
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        centerTitle: false,
      ),
      body: Column(
        children: [
          if (_isUploading)
            LinearProgressIndicator(
              value: _uploadProgress > 0 ? _uploadProgress : null,
              backgroundColor: const Color(0xFFE5E7EB),
              valueColor: const AlwaysStoppedAnimation<Color>(_primaryBlue),
              minHeight: 3,
            ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Preview(
                    images: _images,
                    currentIndex: _currentIndex,
                    pageController: _pageController,
                    onPageChanged: (index) {
                      setState(() {
                        _currentIndex = index;
                      });
                    },
                    onDeleteCurrent: _deleteCurrentImage,
                    onAddPhotosTap: _pickImages,
                  ),
                  if (_images.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _ThumbStrip(
                      images: _images,
                      currentIndex: _currentIndex,
                      maxImages: _maxImages,
                      onSelectIndex: _onTapThumbnail,
                      onReorder: _onReorderThumbnails,
                      onAddTap: _pickImages,
                    ),
                  ],
                  const SizedBox(height: 20),

                  // Write Caption Text Field (exact match to Reels UI)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: TextField(
                      controller: _captionController,
                      focusNode: _captionFocusNode,
                      enabled: !_isUploading,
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
                      _buildQuickChip('# Hashtags', Icons.tag, onTap: _appendHashtag),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // Add location row (opens Interactive Map Picker)
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: (_selectedLocation != null && _selectedLocation!.trim().isNotEmpty)
                            ? const Color(0xFF007AFF)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                        onTap: _openLocationSheet,
                        leading: Icon(
                          (_selectedLocation != null && _selectedLocation!.trim().isNotEmpty)
                              ? Icons.location_on_rounded
                              : Icons.location_on_outlined,
                          color: (_selectedLocation != null && _selectedLocation!.trim().isNotEmpty)
                              ? const Color(0xFFEF0028)
                              : const Color(0xFF0F172A),
                          size: 22,
                        ),
                        title: Text(
                          (_selectedLocation != null && _selectedLocation!.trim().isNotEmpty)
                              ? _selectedLocation!
                              : 'Add location',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF0F172A),
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_selectedLocation != null && _selectedLocation!.trim().isNotEmpty)
                              GestureDetector(
                                onTap: _isUploading
                                    ? null
                                    : () {
                                        setState(() {
                                          _selectedLocation = null;
                                        });
                                      },
                                child: const Padding(
                                  padding: EdgeInsets.only(right: 6),
                                  child: Icon(Icons.close_rounded, color: Color(0xFF64748B), size: 19),
                                ),
                              ),
                            const Icon(Icons.chevron_right, color: Color(0xFF64748B), size: 22),
                          ],
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Enable / Disable Deal Switch Row + Inline Expiry Date & Time Field (exact match to Reels UI)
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
                                    ? (_selectedDeal == null
                                        ? 'Deal Enabled (Tap to setup)'
                                        : 'Deal: ${_selectedDeal!['title']}')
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
                              onChanged: _isUploading
                                  ? null
                                  : (value) {
                                      setState(() {
                                        _isDealEnabled = value;
                                      });
                                      if (value) {
                                        _showAddDealModal();
                                      }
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
                                      style: const TextStyle(
                                        color: Color(0xFF065F46),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                if (_selectedDeal!['discount'] != null &&
                                    _selectedDeal!['discount'].toString().trim().isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFF0F2),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: const Color(0xFFFFB3C0)),
                                    ),
                                    child: Text(
                                      'Discount: ${_selectedDeal!['discount']}',
                                      style: const TextStyle(
                                        color: Color(0xFFC40020),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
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
                                    style: const TextStyle(
                                      color: Color(0xFF1D4ED8),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                          ],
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
                                    _selectedDeal?['dealExpiryDateTime'] ??
                                        _selectedDeal?['dealExpiry'],
                                  ) ??
                                  DateTime.now().add(const Duration(days: 7));
                              final dateLabel =
                                  '${currentExpiryDt.day.toString().padLeft(2, '0')}/${currentExpiryDt.month.toString().padLeft(2, '0')}/${currentExpiryDt.year}';
                              final timeLabel = TimeOfDay.fromDateTime(currentExpiryDt).format(ctx);

                              return Row(
                                children: [
                                  Expanded(
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(10),
                                      onTap: () async {
                                        final pickedDate = await showDatePicker(
                                          context: context,
                                          initialDate: currentExpiryDt.isBefore(DateTime.now())
                                              ? DateTime.now()
                                              : currentExpiryDt,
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
                                              'title': 'Flat off · Chicken Tikka Masala',
                                              'offerPrice': '₹17.00',
                                              'price': '₹17.00',
                                              'originalPrice': '₹20.00',
                                              'discount': '15% OFF',
                                              'dealSwipeLimit': 1,
                                              'maxSwipes': 1,
                                            };
                                            _selectedDeal!['dealExpiry'] =
                                                updatedDt.toIso8601String();
                                            _selectedDeal!['dealExpiryDateTime'] =
                                                updatedDt.toIso8601String();
                                          });
                                        }
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF8FAFC),
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: const Color(0xFFCBD5E1)),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(
                                              Icons.calendar_today_outlined,
                                              size: 16,
                                              color: Color(0xFF0B6638),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                dateLabel,
                                                style: const TextStyle(
                                                  color: Color(0xFF0F172A),
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                ),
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
                                              'title': 'Flat off · Chicken Tikka Masala',
                                              'offerPrice': '₹17.00',
                                              'price': '₹17.00',
                                              'originalPrice': '₹20.00',
                                              'discount': '15% OFF',
                                              'dealSwipeLimit': 1,
                                              'maxSwipes': 1,
                                            };
                                            _selectedDeal!['dealExpiry'] =
                                                updatedDt.toIso8601String();
                                            _selectedDeal!['dealExpiryDateTime'] =
                                                updatedDt.toIso8601String();
                                          });
                                        }
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF8FAFC),
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: const Color(0xFFCBD5E1)),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(
                                              Icons.access_time_rounded,
                                              size: 16,
                                              color: Color(0xFF0B6638),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                timeLabel,
                                                style: const TextStyle(
                                                  color: Color(0xFF0F172A),
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                ),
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
                          const SizedBox(height: 8),
                          InkWell(
                            onTap: _showAddDealModal,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Row(
                                children: [
                                  Text(
                                    _selectedDeal == null
                                        ? 'Setup Deal Offer Details'
                                        : 'Edit Deal Offer Details',
                                    style: const TextStyle(
                                      color: Color(0xFF007AFF),
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const Spacer(),
                                  const Icon(
                                    Icons.chevron_right,
                                    color: Color(0xFF64748B),
                                    size: 20,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Dynamic Suggested Location Chips (GPS + Shop + Recent + Pick on Map)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ActionChip(
                            avatar: const Icon(Icons.map_outlined, size: 16, color: Color(0xFFEF0028)),
                            label: const Text('Pick on Map'),
                            onPressed: _isUploading ? null : _openLocationSheet,
                            backgroundColor: const Color(0xFFFFF5F6),
                            labelStyle: const TextStyle(
                              color: Color(0xFFEF0028),
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: const BorderSide(color: Color(0xFFFFC5CE)),
                            ),
                          ),
                        ),
                        if (_isLoadingLocations && _suggestedLocations.isEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 13,
                                  height: 13,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF64748B)),
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Detecting nearby locations...',
                                  style: TextStyle(
                                    color: Color(0xFF64748B),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ..._suggestedLocations.map((loc) {
                          final isSelected = _selectedLocation == loc;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(loc),
                              selected: isSelected,
                              onSelected: _isUploading
                                  ? null
                                  : (selected) {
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
                                side: BorderSide(
                                  color: isSelected
                                      ? const Color(0xFF007AFF)
                                      : const Color(0xFFE2E8F0),
                                ),
                              ),
                            ),
                          );
                        }),
                      ],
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
                            style: TextStyle(
                              color: Color(0xFF475569),
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        // Comments Switch
                        Row(
                          children: [
                            Icon(
                              _allowComments
                                  ? Icons.chat_bubble_outline
                                  : Icons.speaker_notes_off_outlined,
                              color: const Color(0xFF0F172A),
                              size: 20,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Comments',
                                    style: TextStyle(
                                      color: Color(0xFF0F172A),
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    _allowComments
                                        ? 'Allow comments on this post'
                                        : 'Comments turned off (hidden)',
                                    style: TextStyle(
                                      color: _allowComments
                                          ? const Color(0xFF64748B)
                                          : const Color(0xFFEF0028),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch(
                              value: _allowComments,
                              activeColor: const Color(0xFF007AFF),
                              onChanged: _isUploading
                                  ? null
                                  : (val) {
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
                              _allowLikes
                                  ? Icons.favorite_border
                                  : Icons.heart_broken_outlined,
                              color: const Color(0xFF0F172A),
                              size: 20,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Likes',
                                    style: TextStyle(
                                      color: Color(0xFF0F172A),
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    _allowLikes
                                        ? 'Show likes and allow liking'
                                        : 'Likes turned off (hidden)',
                                    style: TextStyle(
                                      color: _allowLikes
                                          ? const Color(0xFF64748B)
                                          : const Color(0xFFEF0028),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch(
                              value: _allowLikes,
                              activeColor: const Color(0xFF007AFF),
                              onChanged: _isUploading
                                  ? null
                                  : (val) {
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
                              _allowSharing
                                  ? Icons.send_rounded
                                  : Icons.send_and_archive_outlined,
                              color: const Color(0xFF0F172A),
                              size: 20,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Sharing',
                                    style: TextStyle(
                                      color: Color(0xFF0F172A),
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    _allowSharing
                                        ? 'Allow sharing this post'
                                        : 'Sharing turned off (hidden)',
                                    style: TextStyle(
                                      color: _allowSharing
                                          ? const Color(0xFF64748B)
                                          : const Color(0xFFEF0028),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch(
                              value: _allowSharing,
                              activeColor: const Color(0xFF007AFF),
                              onChanged: _isUploading
                                  ? null
                                  : (val) {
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
                ],
              ),
            ),
          ),
          _BottomBar(
            imageCount: _images.length,
            isUploading: _isUploading,
            onSaveDraft: _onSaveDraft,
            onShare: _onShare,
          ),
        ],
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  final List<String> images;
  final int currentIndex;
  final PageController pageController;
  final ValueChanged<int> onPageChanged;
  final VoidCallback onDeleteCurrent;
  final VoidCallback onAddPhotosTap;

  const _Preview({
    required this.images,
    required this.currentIndex,
    required this.pageController,
    required this.onPageChanged,
    required this.onDeleteCurrent,
    required this.onAddPhotosTap,
  });

  Widget _buildImageItem(String path) {
    final String cleanPath =
        path.startsWith('file://') ? path.replaceFirst('file://', '') : path;
    final Widget img = cleanPath.startsWith('http')
        ? Image.network(
            cleanPath,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Center(
              child: Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48),
            ),
          )
        : Image.file(
            File(cleanPath),
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Center(
              child: Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48),
            ),
          );

    return InteractiveViewer(
      minScale: 1.0,
      maxScale: 4.0,
      child: Center(child: img),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (images.isEmpty) {
      return AspectRatio(
        aspectRatio: 4 / 5,
        child: InkWell(
          onTap: onAddPhotosTap,
          borderRadius: BorderRadius.circular(20),
          child: CustomPaint(
            painter: _DashedRectPainter(
              color: const Color(0xFFCBD5E1),
              strokeWidth: 1.6,
              radius: 20,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A7AFF).withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.add_photo_alternate_outlined,
                      color: Color(0xFF0A7AFF),
                      size: 32,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Add photos',
                    style: TextStyle(
                      color: Color(0xFF111827),
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Up to 10',
                    style: TextStyle(
                      color: Color(0xFF6B7280),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final int safeIndex = currentIndex.clamp(0, images.length - 1);

    return AspectRatio(
      aspectRatio: 4 / 5,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Container(
          color: Colors.black,
          child: Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                controller: pageController,
                itemCount: images.length,
                onPageChanged: onPageChanged,
                itemBuilder: (context, index) => _buildImageItem(images[index]),
              ),
              Positioned(
                top: 12,
                left: 12,
                child: Material(
                  color: Colors.black.withOpacity(0.55),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: onDeleteCurrent,
                    child: const Padding(
                      padding: EdgeInsets.all(8.0),
                      child: Icon(
                        Icons.delete_outline_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ),
              if (images.length > 1)
                Positioned(
                  top: 12,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.6),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${safeIndex + 1}/${images.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              if (images.length > 1)
                Positioned(
                  bottom: 12,
                  left: 0,
                  right: 0,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List<Widget>.generate(images.length, (int i) {
                      final bool isActive = i == safeIndex;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOut,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        height: 6,
                        width: isActive ? 18 : 6,
                        decoration: BoxDecoration(
                          color: isActive
                              ? Colors.white
                              : Colors.white.withOpacity(0.45),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      );
                    }),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThumbStrip extends StatelessWidget {
  final List<String> images;
  final int currentIndex;
  final int maxImages;
  final ValueChanged<int> onSelectIndex;
  final ReorderCallback onReorder;
  final VoidCallback onAddTap;

  const _ThumbStrip({
    required this.images,
    required this.currentIndex,
    required this.maxImages,
    required this.onSelectIndex,
    required this.onReorder,
    required this.onAddTap,
  });

  Widget _buildThumbImage(String path) {
    final String cleanPath =
        path.startsWith('file://') ? path.replaceFirst('file://', '') : path;
    if (cleanPath.startsWith('http')) {
      return Image.network(
        cleanPath,
        fit: BoxFit.cover,
        width: 68,
        height: 68,
        errorBuilder: (_, __, ___) => const ColoredBox(
          color: Color(0xFFE5E7EB),
          child: Icon(Icons.image_not_supported_outlined, size: 20),
        ),
      );
    }
    return Image.file(
      File(cleanPath),
      fit: BoxFit.cover,
      width: 68,
      height: 68,
      errorBuilder: (_, __, ___) => const ColoredBox(
        color: Color(0xFFE5E7EB),
        child: Icon(Icons.image_not_supported_outlined, size: 20),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 68,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            ReorderableListView.builder(
              scrollDirection: Axis.horizontal,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: true,
              onReorder: onReorder,
              proxyDecorator: (Widget child, int index, Animation<double> animation) {
                return Material(
                  color: Colors.transparent,
                  elevation: 4,
                  borderRadius: BorderRadius.circular(12),
                  child: child,
                );
              },
              itemCount: images.length,
              itemBuilder: (BuildContext context, int index) {
                final String path = images[index];
                final bool isSelected = index == currentIndex;
                return Padding(
                  key: ValueKey<String>('thumb_${index}_$path'),
                  padding: const EdgeInsets.only(right: 10),
                  child: GestureDetector(
                    onTap: () => onSelectIndex(index),
                    child: Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: isSelected
                            ? Border.all(color: const Color(0xFF0A7AFF), width: 2)
                            : Border.all(color: Colors.transparent, width: 2),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _buildThumbImage(path),
                            if (index == 0)
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 2),
                                  color: Colors.black.withOpacity(0.6),
                                  alignment: Alignment.center,
                                  child: const Text(
                                    'Cover',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  final int imageCount;
  final bool isUploading;
  final VoidCallback onSaveDraft;
  final VoidCallback onShare;

  const _BottomBar({
    required this.imageCount,
    required this.isUploading,
    required this.onSaveDraft,
    required this.onShare,
  });

  @override
  Widget build(BuildContext context) {
    final bool isEnabled = imageCount > 0 && !isUploading;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton(
                      onPressed: isEnabled ? onSaveDraft : null,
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
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      onPressed: isEnabled ? onShare : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF007AFF),
                        disabledBackgroundColor:
                            const Color(0xFF007AFF).withOpacity(0.4),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: isUploading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                valueColor:
                                    AlwaysStoppedAnimation<Color>(Colors.white),
                              ),
                            )
                          : Text(
                              imageCount > 1 ? 'Share ($imageCount)' : 'Share',
                              style: const TextStyle(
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
              'Learn more about Posts.',
              style: TextStyle(
                color: Color(0xFF007AFF),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedRectPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;
  final double radius;

  const _DashedRectPainter({
    required this.color,
    required this.strokeWidth,
    required this.radius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final RRect rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final Path path = Path()..addRRect(rrect);

    const double dashWidth = 6.0;
    const double dashSpace = 4.0;
    for (final metric in path.computeMetrics()) {
      double distance = 0.0;
      while (distance < metric.length) {
        final double next = (distance + dashWidth).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRectPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.radius != radius;
  }
}
