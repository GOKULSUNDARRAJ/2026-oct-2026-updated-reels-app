import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'edit_reel_screen.dart';
import 'edit_post_screen.dart';
import 'publish_post_screen.dart';
import 'instagram_camera_screen.dart';
import 'ai_generation_screen.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'services/template_service.dart';
import 'services/instagram_sync_service.dart';
import 'screens/instagram_sync_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'login_screen.dart';

class NewMediaScreen extends StatefulWidget {
  final bool isStandaloneAdmin;
  final String initialMode;
  const NewMediaScreen({super.key, this.isStandaloneAdmin = false, this.initialMode = 'REEL'});

  @override
  State<NewMediaScreen> createState() => _NewMediaScreenState();
}

class _NewMediaScreenState extends State<NewMediaScreen> {
  static List<AssetEntity> _staticAssetsCache = [];
  final ScrollController _scrollController = ScrollController();
  late String _activeMode; // 'AI EDIT', 'POST', or 'REEL'
  bool _isMultipleSelect = false;
  final List<int> _selectedIndices = [];
  List<AssetEntity> _assets = [];
  bool _hasPermission = false;
  bool _isLoadingAssets = true;
  bool _isShopOwner = true;
  
  AssetPathEntity? _recentPath;
  int _currentPage = 0;
  bool _isLoadingMore = false;
  bool _hasMoreAssets = true;

  @override
  void initState() {
    super.initState();
    _activeMode = widget.initialMode;
    if (_staticAssetsCache.isNotEmpty) {
      _assets = List.from(_staticAssetsCache);
      _hasPermission = true;
      _isLoadingAssets = false;
    }
    _scrollController.addListener(_onScroll);
    _checkRole();
    _requestAssets();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 400) {
      _loadMoreAssets();
    }
  }

  Future<void> _checkRole() async {
    setState(() {
      _isShopOwner = true;
    });
  }

  Future<void> _requestAssets({bool showShimmer = false}) async {
    if ((showShimmer || _assets.isEmpty) && mounted) {
      setState(() {
        _isLoadingAssets = true;
      });
    }
    try {
      final PermissionState ps = await PhotoManager.requestPermissionExtend();
      if (ps.isAuth || ps.hasAccess) {
        if (mounted) {
          setState(() {
            _hasPermission = true;
          });
        }

        final filterOption = FilterOptionGroup(
          orders: [
            const OrderOption(
              type: OrderOptionType.createDate,
              asc: false,
            ),
          ],
        );

        final List<AssetPathEntity> paths = await PhotoManager.getAssetPathList(
          type: RequestType.common,
          onlyAll: true,
          filterOption: filterOption,
        );

        if (paths.isNotEmpty) {
          _recentPath = paths.first;
          _currentPage = 0;
          _hasMoreAssets = true;

          final List<AssetEntity> freshAssets = await _recentPath!.getAssetListPaged(
            page: 0,
            size: 200,
          );

          _staticAssetsCache = List.from(freshAssets);
          if (mounted) {
            setState(() {
              _assets = List.from(freshAssets);
              _isLoadingAssets = false;
            });
          }
        } else {
          _staticAssetsCache = [];
          if (mounted) {
            setState(() {
              _assets = [];
              _isLoadingAssets = false;
            });
          }
        }
      } else {
        _staticAssetsCache = [];
        if (mounted) {
          setState(() {
            _hasPermission = false;
            _assets = [];
            _isLoadingAssets = false;
          });
        }
      }
    } catch (e) {
      debugPrint('Error loading assets: $e');
      if (mounted) {
        setState(() {
          _isLoadingAssets = false;
        });
      }
    }
  }

  Future<void> _loadMoreAssets() async {
    if (_isLoadingMore || !_hasMoreAssets || _recentPath == null) return;
    _isLoadingMore = true;
    try {
      _currentPage++;
      final List<AssetEntity> newPage = await _recentPath!.getAssetListPaged(
        page: _currentPage,
        size: 200,
      );
      if (newPage.isEmpty) {
        _hasMoreAssets = false;
      } else {
        if (mounted) {
          setState(() {
            _assets.addAll(newPage);
            _staticAssetsCache = List.from(_assets);
          });
        }
      }
    } catch (e) {
      debugPrint('Error loading more assets: $e');
    } finally {
      _isLoadingMore = false;
    }
  }

  String _formatDurationSeconds(int seconds) {
    final int m = seconds ~/ 60;
    final int s = seconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  final ImagePicker _picker = ImagePicker();

  void _showComingNextVersionDialog(String featureName, {bool isInstagram = false}) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 18),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: isInstagram
                      ? const [Color(0xFF833AB4), Color(0xFFFD1D1D), Color(0xFFFCB045)]
                      : const [Color(0xFF7C3AED), Color(0xFFEF0028)],
                ),
              ),
              child: Icon(
                isInstagram ? Icons.camera_alt_rounded : Icons.auto_awesome,
                color: Colors.white,
                size: 28,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '$featureName — Coming Soon',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF0F172A),
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '$featureName will be released in the next version. Stay tuned!',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF475569),
                fontSize: 14,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: ElevatedButton(
                onPressed: () => Navigator.of(ctx).pop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F172A),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'OK',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAIGenerationPage({
    String? mediaPath,
    bool isVideo = false,
    Uint8List? thumbnailBytes,
    int durationSeconds = 5,
  }) async {
    final List<VideoClip> initialClips = [];
    if (mediaPath != null && mediaPath.isNotEmpty) {
      final int safeSec = durationSeconds > 0 ? durationSeconds : 5;
      final Duration clipDur = Duration(seconds: safeSec);
      initialClips.add(
        VideoClip(
          id: 'ai_src_${DateTime.now().millisecondsSinceEpoch}',
          mediaPath: mediaPath,
          thumbnailBytes: thumbnailBytes,
          sourceDuration: clipDur,
          trimStart: Duration.zero,
          trimEnd: clipDur,
          isVideo: isVideo,
        ),
      );
    }

    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AIGenerationScreen(
          videoClips: initialClips,
          textClips: const [],
          selectedStickers: const [],
          stickerPositions: const [],
        ),
      ),
    );

    if (!mounted || result is! Map) return;
    final dynamic rawClips = result['clips'];
    if (rawClips is List && rawClips.isNotEmpty) {
      final VideoClip? finalClip =
          rawClips.last is VideoClip ? rawClips.last as VideoClip : null;
      if (finalClip != null &&
          finalClip.mediaPath != null &&
          finalClip.mediaPath!.isNotEmpty) {
        if (finalClip.isVideo) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => EditReelScreen(
                isVideo: true,
                mediaPath: finalClip.mediaPath,
                thumbnailBytes: finalClip.thumbnailBytes,
              ),
            ),
          );
        } else {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => EditPostScreen(
                mediaPath: finalClip.mediaPath,
                thumbnailBytes: finalClip.thumbnailBytes,
              ),
            ),
          );
        }
      }
    }
  }

  Future<void> _pickFromStorage() async {
    try {
      final XFile? media = await _picker.pickMedia();
      if (media != null && mounted) {
        final isVideo = media.path.toLowerCase().endsWith('.mp4') ||
            media.path.toLowerCase().endsWith('.mov') ||
            media.path.toLowerCase().endsWith('.mkv') ||
            media.path.toLowerCase().endsWith('.avi') ||
            media.path.toLowerCase().endsWith('.webm');
        if (_activeMode == 'AI EDIT') {
          await _openAIGenerationPage(
            mediaPath: media.path,
            isVideo: isVideo,
          );
        } else if (_activeMode == 'REEL') {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => EditReelScreen(
                isVideo: isVideo,
                mediaPath: media.path,
              ),
            ),
          );
        } else {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => EditPostScreen(
                mediaPath: media.path,
              ),
            ),
          );
        }
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error picking media: $e')),
      );
    }
  }

  void _openCameraCapture() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => InstagramCameraScreen(
          initialMode: _activeMode == 'AI EDIT' ? 'REEL' : _activeMode,
        ),
      ),
    );
  }

  Future<void> _showDraftsSheet() async {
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

      if (!mounted) return;

      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: const Color(0xFF141416),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (context) {
          return StatefulBuilder(
            builder: (context, setSheetState) {
              return Container(
                height: MediaQuery.of(context).size.height * 0.85,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Drag Handle
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'Drafts',
                              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                            if (drafts.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.white12,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${drafts.length}',
                                  style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ],
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, color: Colors.white70),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (drafts.isEmpty)
                      const Expanded(
                        child: Center(
                          child: Text(
                            'No saved drafts yet.',
                            style: TextStyle(color: Colors.white38, fontSize: 14),
                          ),
                        ),
                      )
                    else
                      Expanded(
                        child: GridView.builder(
                          physics: const BouncingScrollPhysics(),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            crossAxisSpacing: 4,
                            mainAxisSpacing: 4,
                            childAspectRatio: 9 / 16,
                          ),
                          itemCount: drafts.length,
                          itemBuilder: (context, idx) {
                            final draft = drafts[idx] as Map<String, dynamic>;
                            return GestureDetector(
                              onTap: () {
                                Navigator.pop(context); // Close bottom sheet
                                final bool isPostDraft = draft['isPostMode'] == true;
                                if (isPostDraft) {
                                  final List<String> draftImages = (draft['imagePaths'] is List)
                                      ? (draft['imagePaths'] as List).map((e) => e.toString()).toList()
                                      : (draft['mediaPath'] != null ? <String>[draft['mediaPath'].toString()] : <String>[]);
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => PublishPostScreen(
                                        initialImages: draftImages,
                                        mediaPath: draft['mediaPath']?.toString(),
                                        initialCaption: draft['caption']?.toString(),
                                        initialLocation: draft['selectedLocation']?.toString(),
                                        initialIsDealEnabled: draft['isDealEnabled'] == true,
                                        initialDeal: draft['selectedDeal'] is Map<String, dynamic>
                                            ? draft['selectedDeal'] as Map<String, dynamic>
                                            : (draft['selectedDeal'] is Map
                                                ? Map<String, dynamic>.from(draft['selectedDeal'] as Map)
                                                : null),
                                        musicName: draft['musicName']?.toString(),
                                        musicUrl: draft['musicUrl']?.toString(),
                                        filterName: draft['filterName']?.toString(),
                                        draftId: draft['id']?.toString(),
                                      ),
                                    ),
                                  );
                                } else {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => EditReelScreen(
                                        isVideo: draft['isVideo'] ?? true,
                                        mediaPath: draft['mediaPath'],
                                        mockUrl: draft['mockUrl'],
                                        initialDraft: draft,
                                      ),
                                    ),
                                  );
                                }
                              },
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    // Thumbnail preview
                                    DraftGridThumbnail(draft: draft),

                                    // Top-right Reel Icon Badge (matching user reference)
                                    Positioned(
                                      top: 6,
                                      right: 6,
                                      child: Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withOpacity(0.55),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.movie_outlined,
                                          color: Colors.white,
                                          size: 13,
                                        ),
                                      ),
                                    ),

                                    // Top-left Delete Button
                                    Positioned(
                                      top: 5,
                                      left: 5,
                                      child: GestureDetector(
                                        onTap: () async {
                                          final confirm = await showDialog<bool>(
                                            context: context,
                                            builder: (ctx) => AlertDialog(
                                              backgroundColor: const Color(0xFF212124),
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                              title: const Text('Discard Draft?', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
                                              content: const Text('Are you sure you want to delete this draft?', style: TextStyle(color: Colors.white70, fontSize: 14)),
                                              actions: [
                                                TextButton(
                                                  onPressed: () => Navigator.pop(ctx, false),
                                                  child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
                                                ),
                                                TextButton(
                                                  onPressed: () => Navigator.pop(ctx, true),
                                                  child: const Text('Delete', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                                                ),
                                              ],
                                            ),
                                          );
                                          if (confirm == true) {
                                            setSheetState(() {
                                              drafts.removeAt(idx);
                                            });
                                            await file.writeAsString(json.encode(drafts));
                                          }
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.all(3.5),
                                          decoration: BoxDecoration(
                                            color: Colors.black.withOpacity(0.6),
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(
                                            Icons.close_rounded,
                                            color: Colors.white70,
                                            size: 13,
                                          ),
                                        ),
                                      ),
                                    ),

                                    // Bottom Gradient overlay with date/time
                                    Positioned(
                                      bottom: 0,
                                      left: 0,
                                      right: 0,
                                      child: Container(
                                        padding: const EdgeInsets.fromLTRB(6, 16, 6, 6),
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.bottomCenter,
                                            end: Alignment.topCenter,
                                            colors: [
                                              Colors.black.withOpacity(0.75),
                                              Colors.transparent,
                                            ],
                                          ),
                                        ),
                                        child: Text(
                                          draft['dateCreated'] != null
                                              ? DateTime.parse(draft['dateCreated']).toLocal().toString().substring(11, 16)
                                              : '',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                          ),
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
                  ],
                ),
              );
            },
          );
        },
      );
    } catch (e) {
      print('Error opening drafts: $e');
    }
  }

  Future<void> _showTemplatesSheet() async {
    List<Map<String, dynamic>> templates = [];
    try {
      debugPrint('LOGCAT_DEBUG_TEMPLATE: [Shop UI] Opening Templates sheet. Fetching latest templates from cloud...');
      templates = await TemplateService.instance.fetchTemplates();
      debugPrint('LOGCAT_DEBUG_TEMPLATE: [Shop UI] Displaying ${templates.length} templates');
    } catch (e) {
      debugPrint('LOGCAT_DEBUG_TEMPLATE: [Shop UI Error] $e');
    }

    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141416),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              height: MediaQuery.of(context).size.height * 0.85,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'Reels Templates',
                            style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          if (templates.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.white12,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '${templates.length}',
                                style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, color: Colors.white70),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (templates.isEmpty)
                    const Expanded(
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.dashboard_customize_outlined, size: 48, color: Colors.white38),
                            SizedBox(height: 14),
                            Text(
                              'No Templates Available',
                              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                            SizedBox(height: 6),
                            Text(
                              'Templates created by Admin will appear here.',
                              style: TextStyle(color: Colors.white54, fontSize: 13),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Expanded(
                      child: GridView.builder(
                        physics: const BouncingScrollPhysics(),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 4,
                          mainAxisSpacing: 4,
                          childAspectRatio: 9 / 16,
                        ),
                        itemCount: templates.length,
                        itemBuilder: (context, idx) {
                          final t = templates[idx];
                          final int clipsCount = (t['videoClips'] is List) ? (t['videoClips'] as List).length : 1;
                          final String title = (t['title'] ?? 'Template').toString();

                          return GestureDetector(
                            onTap: () {
                              Navigator.pop(context); // Close bottom sheet
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => EditReelScreen(
                                    isVideo: t['isVideo'] ?? true,
                                    mediaPath: t['mediaPath'],
                                    mockUrl: t['mockUrl'],
                                    initialDraft: t,
                                  ),
                                ),
                              );
                            },
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  // Thumbnail Preview
                                  TemplateGridThumbnail(template: t),

                                  // Subtle gradient overlay for text readability
                                  Positioned.fill(
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            Colors.black.withOpacity(0.35),
                                            Colors.transparent,
                                            Colors.transparent,
                                            Colors.black.withOpacity(0.85),
                                          ],
                                          stops: const [0.0, 0.25, 0.55, 1.0],
                                        ),
                                      ),
                                    ),
                                  ),

                                  // Top-Right Template Badge Icon
                                  Positioned(
                                    top: 6,
                                    right: 6,
                                    child: Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withOpacity(0.55),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.movie_outlined,
                                        color: Colors.white,
                                        size: 13,
                                      ),
                                    ),
                                  ),

                                  // Top-Left Admin Delete Button (if admin)
                                  if (widget.isStandaloneAdmin)
                                    Positioned(
                                      top: 5,
                                      left: 5,
                                      child: GestureDetector(
                                        onTap: () async {
                                          final confirm = await showDialog<bool>(
                                            context: context,
                                            builder: (ctx) => AlertDialog(
                                              backgroundColor: const Color(0xFF212124),
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                              title: const Text('Delete Template?', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
                                              content: const Text('Are you sure you want to remove this template?', style: TextStyle(color: Colors.white70, fontSize: 14)),
                                              actions: [
                                                TextButton(
                                                  onPressed: () => Navigator.pop(ctx, false),
                                                  child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
                                                ),
                                                TextButton(
                                                  onPressed: () => Navigator.pop(ctx, true),
                                                  child: const Text('Delete', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                                                ),
                                              ],
                                            ),
                                          );
                                          if (confirm == true) {
                                            final templateId = t['id']?.toString() ?? '';
                                            setModalState(() {
                                              templates.removeAt(idx);
                                            });
                                            if (templateId.isNotEmpty) {
                                              await TemplateService.instance.deleteTemplate(templateId);
                                            }
                                          }
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.all(3.5),
                                          decoration: BoxDecoration(
                                            color: Colors.black.withOpacity(0.6),
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(
                                            Icons.close_rounded,
                                            color: Colors.white,
                                            size: 14,
                                          ),
                                        ),
                                      ),
                                    ),

                                  // Bottom Info (Title & Clips count badge)
                                  Positioned(
                                    bottom: 6,
                                    left: 6,
                                    right: 6,
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          title,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            shadows: [Shadow(color: Colors.black, blurRadius: 4)],
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF007AFF).withOpacity(0.85),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            clipsCount > 1 ? '$clipsCount clips' : 'Template',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 9,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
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

  void _handleItemTap(int index, Map<String, dynamic> item) {
    if (item['type'] == 'camera') {
      _openCameraCapture();
      return;
    }

    setState(() {
      if (_isMultipleSelect) {
        if (_selectedIndices.contains(index)) {
          _selectedIndices.remove(index);
        } else {
          _selectedIndices.add(index);
        }
      } else {
        _selectedIndices.clear();
        _selectedIndices.add(index);
        _navigateToDetailsScreen(item);
      }
    });
  }

  Future<void> _navigateToDetailsScreen(Map<String, dynamic> item) async {
    final asset = item['asset'] as AssetEntity?;
    if (asset != null) {
      final File? file = await asset.file;
      final Uint8List? thumb = await asset.thumbnailData;
      if (file != null && mounted) {
        if (_activeMode == 'AI EDIT') {
          await _openAIGenerationPage(
            mediaPath: file.path,
            isVideo: asset.type == AssetType.video,
            thumbnailBytes: thumb,
            durationSeconds: asset.type == AssetType.video ? asset.duration : 5,
          );
        } else if (_activeMode == 'REEL') {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => EditReelScreen(
                isVideo: asset.type == AssetType.video,
                mediaPath: file.path,
                thumbnailBytes: thumb,
              ),
            ),
          );
        } else {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => EditPostScreen(
                mediaPath: file.path,
                thumbnailBytes: thumb,
              ),
            ),
          );
        }
      }
    } else {
      final String path = item['url'] ?? item['path'] ?? '';
      final bool isVid = item['type'] == 'video' ||
          path.toLowerCase().endsWith('.mp4') ||
          path.toLowerCase().endsWith('.mov') ||
          path.toLowerCase().endsWith('.webm');
      if (_activeMode == 'AI EDIT') {
        await _openAIGenerationPage(
          mediaPath: path.isNotEmpty ? path : null,
          isVideo: isVid,
        );
      } else if (_activeMode == 'REEL') {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => EditReelScreen(
              isVideo: isVid,
              mediaPath: path.startsWith('/') ? path : null,
              mockUrl: path.startsWith('http') ? path : null,
            ),
          ),
        );
      } else {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => EditPostScreen(
              mediaPath: path.startsWith('/') ? path : null,
              mockUrl: path.startsWith('http') ? path : null,
            ),
          ),
        );
      }
    }
  }

  Future<void> _handleAssetTap(AssetEntity asset, int index) async {
    if (_isMultipleSelect) {
      setState(() {
        if (_selectedIndices.contains(index)) {
          _selectedIndices.remove(index);
        } else {
          _selectedIndices.add(index);
        }
      });
    } else {
      final File? file = await asset.file;
      final Uint8List? thumb = await asset.thumbnailData;
      if (file != null && mounted) {
        if (_activeMode == 'AI EDIT') {
          await _openAIGenerationPage(
            mediaPath: file.path,
            isVideo: asset.type == AssetType.video,
            thumbnailBytes: thumb,
            durationSeconds: asset.type == AssetType.video ? asset.duration : 5,
          );
        } else if (_activeMode == 'REEL') {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => EditReelScreen(
                isVideo: asset.type == AssetType.video,
                mediaPath: file.path,
                thumbnailBytes: thumb,
              ),
            ),
          );
        } else {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => EditPostScreen(
                mediaPath: file.path,
                thumbnailBytes: thumb,
              ),
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Map<String, dynamic>> displayItems = [];

    // Always add camera first when showing real media grid
    displayItems.add({'type': 'camera'});

    for (final asset in _assets) {
      if (_activeMode == 'POST' && asset.type != AssetType.image) continue;
      if (asset.type != AssetType.image && asset.type != AssetType.video) continue;
      displayItems.add({
        'type': asset.type == AssetType.video ? 'video' : 'image',
        'asset': asset,
        'duration': asset.type == AssetType.video ? _formatDurationSeconds(asset.duration) : '',
      });
    }

    final bool hasMediaItems = displayItems.length > 1;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Top Header Bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: SizedBox(
                    height: 36,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: IconButton(
                            icon: Icon(
                              widget.isStandaloneAdmin ? Icons.logout_rounded : Icons.close_rounded,
                              color: Colors.white,
                              size: 26,
                            ),
                            onPressed: () async {
                              if (widget.isStandaloneAdmin) {
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    backgroundColor: const Color(0xFF212124),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                    title: const Text('Logout', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                    content: const Text('Are you sure you want to log out from admin?', style: TextStyle(color: Colors.white70)),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(ctx, false),
                                        child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
                                      ),
                                      TextButton(
                                        onPressed: () => Navigator.pop(ctx, true),
                                        child: const Text('Logout', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirm == true) {
                                  final prefs = await SharedPreferences.getInstance();
                                  await prefs.clear();
                                  if (context.mounted) {
                                    Navigator.pushAndRemoveUntil(
                                      context,
                                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                                      (route) => false,
                                    );
                                  }
                                }
                              } else {
                                Navigator.pop(context);
                              }
                            },
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                          ),
                        ),
                        Text(
                          _activeMode == 'REEL'
                              ? 'New reel'
                              : (_activeMode == 'AI EDIT' ? 'AI Edit' : 'New post'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: GestureDetector(
                            onTap: () => _showComingNextVersionDialog('AI Edit'),
                            behavior: HitTestBehavior.opaque,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFF7C3AED), Color(0xFFEF0028)],
                                ),
                                borderRadius: BorderRadius.circular(18),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF7C3AED).withValues(alpha: 0.35),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.auto_awesome, color: Colors.white, size: 15),
                                  SizedBox(width: 4),
                                  Text(
                                    'AI Edit',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // 2. Drafts & Instagram Row (Only visible in REEL mode)
                if (_activeMode == 'REEL')
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: _showDraftsSheet,
                            icon: const Icon(Icons.grid_view_rounded, size: 17),
                            label: const Text('Drafts', overflow: TextOverflow.ellipsis),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1C1C1E),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 6),
                              elevation: 0,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ValueListenableBuilder<int>(
                            valueListenable: InstagramSyncService.instance.pendingCountNotifier,
                            builder: (context, igCount, _) {
                              return ElevatedButton.icon(
                                onPressed: () => _showComingNextVersionDialog('Instagram Sync', isInstagram: true),
                                icon: const Icon(Icons.camera_alt_rounded, size: 17, color: Color(0xFFFD1D1D)),
                                label: Text(
                                  igCount > 0 ? 'IG ($igCount)' : 'Instagram',
                                  overflow: TextOverflow.ellipsis,
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF1C1C1E),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 6),
                                  elevation: 0,
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),

                // 3. Dropdown & Multiple Select bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      GestureDetector(
                        onTap: _pickFromStorage,
                        child: Row(
                          children: const [
                            Text(
                              'Recents',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(width: 4),
                            Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white, size: 20),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // 4. Media Grid / Shimmer Loader / Empty State
                Expanded(
                  child: _isLoadingAssets
                      ? GridView.builder(
                          physics: const NeverScrollableScrollPhysics(),
                          padding: const EdgeInsets.symmetric(horizontal: 1),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            crossAxisSpacing: 1,
                            mainAxisSpacing: 1,
                          ),
                          itemCount: 15,
                          itemBuilder: (context, index) {
                            if (index == 0) {
                              return GestureDetector(
                                onTap: _openCameraCapture,
                                child: Container(
                                  color: const Color(0xFF1C1C1E),
                                  child: const Center(
                                    child: Icon(
                                      Icons.camera_alt_outlined,
                                      color: Colors.white,
                                      size: 32,
                                    ),
                                  ),
                                ),
                              );
                            }
                            return const _MediaGridShimmerTile();
                          },
                        )
                      : !hasMediaItems
                          ? _buildEmptyGalleryState()
                          : GridView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.only(left: 1, right: 1, bottom: 90),
                              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 3,
                                crossAxisSpacing: 1,
                                mainAxisSpacing: 1,
                              ),
                              itemCount: displayItems.length,
                              itemBuilder: (context, index) {
                                final item = displayItems[index];
                                final bool isSelected = _selectedIndices.contains(index);

                                if (item['type'] == 'camera') {
                                  return GestureDetector(
                                    onTap: _openCameraCapture,
                                    child: Container(
                                      color: const Color(0xFF1C1C1E),
                                      child: const Center(
                                        child: Icon(
                                          Icons.camera_alt_outlined,
                                          color: Colors.white,
                                          size: 32,
                                        ),
                                      ),
                                    ),
                                  );
                                }

                                final AssetEntity? entity = item['asset'] as AssetEntity?;
                                if (entity == null) return const SizedBox.shrink();

                                return GestureDetector(
                                  onTap: () => _handleAssetTap(entity, index),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      FutureBuilder<Uint8List?>(
                                        future: entity.thumbnailDataWithSize(const ThumbnailSize.square(300)),
                                        builder: (context, snap) {
                                          if (snap.connectionState == ConnectionState.done && snap.data != null) {
                                            return Image.memory(
                                              snap.data!,
                                              fit: BoxFit.cover,
                                            );
                                          }
                                          return const _MediaGridShimmerTile();
                                        },
                                      ),
                                      if (isSelected) Container(color: Colors.black26),
                                      if (item['type'] == 'video')
                                        Positioned(
                                          bottom: 6,
                                          right: 6,
                                          child: Text(
                                            item['duration'] ?? '',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              shadows: [Shadow(color: Colors.black, blurRadius: 4)],
                                            ),
                                          ),
                                        ),
                                      if (_isMultipleSelect)
                                        Positioned(
                                          top: 8,
                                          right: 8,
                                          child: Container(
                                            width: 22,
                                            height: 22,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              border: Border.all(color: Colors.white, width: 1.5),
                                              color: isSelected ? Colors.blue : Colors.transparent,
                                            ),
                                            child: isSelected
                                                ? Center(
                                                    child: Text(
                                                      '${_selectedIndices.indexOf(index) + 1}',
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 11,
                                                        fontWeight: FontWeight.bold,
                                                      ),
                                                    ),
                                                  )
                                                : null,
                                          ),
                                        ),
                                    ],
                                  ),
                                );
                              },
                            ),
                ),
              ],
            ),

            // 5. Bottom Segmented Selector Pill (AI EDIT / POST / REEL)
            if (!widget.isStandaloneAdmin)
              Positioned(
                bottom: 24,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1C1C1E).withOpacity(0.95),
                      borderRadius: BorderRadius.circular(30),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.4),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildModeButton('AI EDIT'),
                        const SizedBox(width: 4),
                        _buildModeButton('POST'),
                        const SizedBox(width: 4),
                        _buildModeButton('REEL'),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyGalleryState() {
    final bool showsVideosAndPhotos = _activeMode == 'REEL' || _activeMode == 'AI EDIT';
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 100),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: const Color(0xFF1C1C1E),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white12),
              ),
              child: Icon(
                !_hasPermission
                    ? Icons.lock_outline_rounded
                    : (_activeMode == 'AI EDIT'
                        ? Icons.auto_awesome
                        : (showsVideosAndPhotos
                            ? Icons.video_library_outlined
                            : Icons.photo_library_outlined)),
                color: Colors.white54,
                size: 34,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              !_hasPermission
                  ? 'Gallery access required'
                  : (showsVideosAndPhotos ? 'No photos or videos found' : 'No photos found'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              !_hasPermission
                  ? 'Allow gallery permission to load your device photos and videos, or capture directly with the camera.'
                  : (showsVideosAndPhotos
                      ? 'Your gallery is empty. Record with your camera or browse files.'
                      : 'No photos available in your gallery yet. Take a photo with your camera or browse files.'),
              style: const TextStyle(
                color: Colors.white54,
                fontSize: 13.5,
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                if (!_hasPermission)
                  ElevatedButton.icon(
                    onPressed: () async {
                      final ps = await PhotoManager.requestPermissionExtend();
                      if (ps.isAuth || ps.hasAccess) {
                        _requestAssets(showShimmer: true);
                      } else {
                        await PhotoManager.openSetting();
                      }
                    },
                    icon: const Icon(Icons.photo_library_rounded, size: 18),
                    label: const Text('Allow Access'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    ),
                  ),
                ElevatedButton.icon(
                  onPressed: _openCameraCapture,
                  icon: const Icon(Icons.camera_alt_outlined, size: 18),
                  label: const Text('Open Camera'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1C1C1E),
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white24),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: _pickFromStorage,
                  icon: const Icon(Icons.folder_open_rounded, size: 18),
                  label: const Text('Browse Files'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1C1C1E),
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white24),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeButton(String mode) {
    final bool isActive = _activeMode == mode;
    final bool isAiTab = mode == 'AI EDIT';
    return GestureDetector(
      onTap: () {
        if (isAiTab) {
          _showComingNextVersionDialog('AI Edit');
          return;
        }
        setState(() {
          _activeMode = mode;
          _selectedIndices.clear();
        });
        _requestAssets();
      },
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: isAiTab ? 16 : 20, vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? Colors.white.withOpacity(0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isAiTab) ...[
              Icon(
                Icons.auto_awesome,
                size: 14,
                color: isActive ? const Color(0xFFC084FC) : Colors.white70,
              ),
              const SizedBox(width: 5),
            ],
            Text(
              mode,
              style: TextStyle(
                color: isActive ? Colors.white : Colors.white70,
                fontSize: 13,
                fontWeight: isActive ? FontWeight.w900 : FontWeight.bold,
                letterSpacing: 1.0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DraftGridThumbnail extends StatefulWidget {
  final Map<String, dynamic> draft;
  const DraftGridThumbnail({super.key, required this.draft});

  @override
  State<DraftGridThumbnail> createState() => _DraftGridThumbnailState();
}

class _DraftGridThumbnailState extends State<DraftGridThumbnail> {
  File? _thumbFile;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadThumbnail();
  }

  Future<void> _loadThumbnail() async {
    try {
      final draft = widget.draft;
      final String? customCover = draft['customCoverPath'] ?? draft['coverImagePath'];
      if (customCover != null && customCover.isNotEmpty && File(customCover).existsSync()) {
        if (mounted) {
          setState(() {
            _thumbFile = File(customCover);
            _isLoading = false;
          });
        }
        return;
      }

      String? mediaPath;
      bool isVideo = draft['isVideo'] ?? true;
      if (draft['videoClips'] is List && (draft['videoClips'] as List).isNotEmpty) {
        final firstClip = (draft['videoClips'] as List).first;
        mediaPath = firstClip['mediaPath']?.toString();
        if (firstClip['isVideo'] != null) isVideo = firstClip['isVideo'] == true;
      }
      if (mediaPath == null || mediaPath.isEmpty) {
        mediaPath = draft['mediaPath']?.toString();
      }

      if (mediaPath != null && mediaPath.isNotEmpty && File(mediaPath).existsSync()) {
        final isImage = mediaPath.toLowerCase().endsWith('.png') ||
            mediaPath.toLowerCase().endsWith('.jpg') ||
            mediaPath.toLowerCase().endsWith('.jpeg') ||
            mediaPath.toLowerCase().endsWith('.webp') ||
            !isVideo;

        if (isImage) {
          if (mounted) {
            setState(() {
              _thumbFile = File(mediaPath!);
              _isLoading = false;
            });
          }
          return;
        }

        // Check cached thumbnail file on disk
        final docsDir = await getApplicationDocumentsDirectory();
        final draftId = draft['id'] ?? 'draft_${mediaPath.hashCode}';
        final cachedPath = '${docsDir.path}/thumb_$draftId.jpg';
        final cachedFile = File(cachedPath);
        if (cachedFile.existsSync() && cachedFile.lengthSync() > 100) {
          if (mounted) {
            setState(() {
              _thumbFile = cachedFile;
              _isLoading = false;
            });
          }
          return;
        }

        // Generate thumbnail via FFmpeg
        final cmd = '-y -i "$mediaPath" -ss 00:00:00 -vframes 1 -f image2 "$cachedPath"';
        final session = await FFmpegKit.execute(cmd);
        final returnCode = await session.getReturnCode();
        if (returnCode != null && returnCode.isValueSuccess() && cachedFile.existsSync()) {
          if (mounted) {
            setState(() {
              _thumbFile = cachedFile;
              _isLoading = false;
            });
          }
          return;
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_thumbFile != null && _thumbFile!.existsSync()) {
      return Image.file(
        _thumbFile!,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
      );
    }
    if (_isLoading) {
      return Container(
        color: const Color(0xFF2C2C2E),
        child: const Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white30),
          ),
        ),
      );
    }
    return Container(
      color: const Color(0xFF2C2C2E),
      child: const Center(
        child: Icon(Icons.movie_outlined, color: Colors.white38, size: 28),
      ),
    );
  }
}

class TemplateGridThumbnail extends StatefulWidget {
  final Map<String, dynamic> template;
  const TemplateGridThumbnail({super.key, required this.template});

  @override
  State<TemplateGridThumbnail> createState() => _TemplateGridThumbnailState();
}

class _TemplateGridThumbnailState extends State<TemplateGridThumbnail> {
  File? _thumbFile;
  String? _networkThumbUrl;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadThumbnail();
  }

  Future<void> _loadThumbnail() async {
    try {
      final t = widget.template;

      // 1. Check direct cover fields (URL first)
      final cover = (t['cover'] ?? t['coverUrl'] ?? t['customCoverUrl'] ?? '').toString().trim();
      if (cover.isNotEmpty && cover.startsWith('http')) {
        if (mounted) {
          setState(() {
            _networkThumbUrl = cover;
            _isLoading = false;
          });
        }
        return;
      }

      final localCover = (t['coverPath'] ?? t['customCoverPath'] ?? t['coverImagePath'] ?? '').toString().trim();
      final cleanLocal = localCover.startsWith('file://') ? localCover.replaceFirst('file://', '') : localCover;
      if (cleanLocal.isNotEmpty && File(cleanLocal).existsSync()) {
        if (mounted) {
          setState(() {
            _thumbFile = File(cleanLocal);
            _isLoading = false;
          });
        }
        return;
      }

      // 2. Check clips
      String? clipPath;
      String? clipUrl;
      if (t['videoClips'] is List && (t['videoClips'] as List).isNotEmpty) {
        for (final c in (t['videoClips'] as List)) {
          if (c is Map) {
            final cu = (c['cover'] ?? c['coverUrl'] ?? c['mockUrl'] ?? c['mediaUrl'] ?? '').toString().trim();
            if (cu.isNotEmpty && cu.startsWith('http')) {
              clipUrl = cu;
              break;
            }
            final cp = (c['coverPath'] ?? c['customCoverPath'] ?? c['localImagePath'] ?? c['mediaPath'] ?? '').toString().trim();
            final cleanCp = cp.startsWith('file://') ? cp.replaceFirst('file://', '') : cp;
            if (cleanCp.isNotEmpty && File(cleanCp).existsSync()) {
              clipPath = cleanCp;
              break;
            }
          }
        }
      }

      if (clipUrl != null && clipUrl.isNotEmpty) {
        if (mounted) {
          setState(() {
            _networkThumbUrl = clipUrl;
            _isLoading = false;
          });
        }
        return;
      }

      if (clipPath != null && clipPath.isNotEmpty) {
        final lower = clipPath.toLowerCase().split('?').first;
        final isImage = lower.endsWith('.jpg') || lower.endsWith('.jpeg') || lower.endsWith('.png') || lower.endsWith('.webp');
        if (isImage) {
          if (mounted) {
            setState(() {
              _thumbFile = File(clipPath!);
              _isLoading = false;
            });
          }
          return;
        }

        // Extract FFmpeg video thumbnail
        final docsDir = await getApplicationDocumentsDirectory();
        final templateId = t['id'] ?? 'template_${clipPath.hashCode}';
        final cachedPath = '${docsDir.path}/thumb_$templateId.jpg';
        final cachedFile = File(cachedPath);
        if (cachedFile.existsSync() && cachedFile.lengthSync() > 100) {
          if (mounted) {
            setState(() {
              _thumbFile = cachedFile;
              _isLoading = false;
            });
          }
          return;
        }

        final cmd = '-y -i "$clipPath" -ss 00:00:00 -vframes 1 -f image2 "$cachedPath"';
        final session = await FFmpegKit.execute(cmd);
        final returnCode = await session.getReturnCode();
        if (returnCode != null && returnCode.isValueSuccess() && cachedFile.existsSync()) {
          if (mounted) {
            setState(() {
              _thumbFile = cachedFile;
              _isLoading = false;
            });
          }
          return;
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_networkThumbUrl != null && _networkThumbUrl!.isNotEmpty) {
      return CachedNetworkImage(
        imageUrl: _networkThumbUrl!,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        placeholder: (_, __) => Container(
          color: const Color(0xFF2C2C2E),
          child: const Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white30),
            ),
          ),
        ),
        errorWidget: (_, __, ___) => Container(
          color: const Color(0xFF2C2C2E),
          child: const Center(
            child: Icon(Icons.movie_outlined, color: Colors.white38, size: 28),
          ),
        ),
      );
    }

    if (_thumbFile != null && _thumbFile!.existsSync()) {
      return Image.file(
        _thumbFile!,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
      );
    }

    if (_isLoading) {
      return const _MediaGridShimmerTile();
    }
    return Container(
      color: const Color(0xFF2C2C2E),
      child: const Center(
        child: Icon(Icons.movie_outlined, color: Colors.white38, size: 28),
      ),
    );
  }
}

/// Smooth animated dark shimmer placeholder tile for gallery, drafts, and templates.
class _MediaGridShimmerTile extends StatefulWidget {
  const _MediaGridShimmerTile();

  @override
  State<_MediaGridShimmerTile> createState() => _MediaGridShimmerTileState();
}

class _MediaGridShimmerTileState extends State<_MediaGridShimmerTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final double slide = (_controller.value * 2.4) - 1.2;
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(slide - 0.8, -0.3),
              end: Alignment(slide + 0.8, 0.3),
              colors: const [
                Color(0xFF1A1A1D),
                Color(0xFF2C2C32),
                Color(0xFF1A1A1D),
              ],
            ),
          ),
        );
      },
    );
  }
}

