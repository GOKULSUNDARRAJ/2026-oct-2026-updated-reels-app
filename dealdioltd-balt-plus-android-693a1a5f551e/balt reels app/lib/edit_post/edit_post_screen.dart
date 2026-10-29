import 'dart:io';
import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:image_picker/image_picker.dart';
import '../publish_post_screen.dart';
import '../music_picker_bottom_sheet.dart';
import '../audio_cache_manager.dart';
import 'models/crop_aspect_ratio.dart';
import 'widgets/photo_crop_canvas.dart';
import 'widgets/post_filters_sheet.dart';
import 'widgets/post_text_overlay_layer.dart';

class _EditablePostPhoto {
  final String id;
  final String? mediaPath;
  final String? mockUrl;
  final Uint8List? thumbnailBytes;
  final GlobalKey<PhotoCropCanvasState> canvasKey = GlobalKey<PhotoCropCanvasState>();

  String? exportedPath;
  String? selectedFilterName;
  ColorFilter? activeColorFilter;
  bool isFitMode = false;
  CropAspectRatioPreset cropPreset = CropAspectRatioPreset.square;
  final List<PostTextOverlayModel> textOverlays = [];

  _EditablePostPhoto({
    required this.id,
    this.mediaPath,
    this.mockUrl,
    this.thumbnailBytes,
  });

  String get displayPath => exportedPath ?? mediaPath ?? mockUrl ?? '';
}

class EditPostScreen extends StatefulWidget {
  final String? mediaPath;
  final List<String>? initialMediaPaths;
  final String? mockUrl;
  final Uint8List? thumbnailBytes;
  final bool returnEditedResult;

  const EditPostScreen({
    super.key,
    this.mediaPath,
    this.initialMediaPaths,
    this.mockUrl,
    this.thumbnailBytes,
    this.returnEditedResult = false,
  });

  @override
  State<EditPostScreen> createState() => _EditPostScreenState();
}

class _EditPostScreenState extends State<EditPostScreen> {
  static const int _maxImages = 10;
  final ImagePicker _picker = ImagePicker();

  final List<_EditablePostPhoto> _photos = [];
  int _currentIndex = 0;

  bool _isCropModeActive = false;
  Timer? _swipeFilterIndicatorTimer;

  // Audio state
  String? _audioTitle;
  String? _audioUrl;
  AudioPlayer? _audioPlayer;
  bool _isPlayingAudio = false;

  // Text overlay editor state
  bool _isEditingText = false;
  final TextEditingController _textController = TextEditingController();
  Color _selectedTextColor = Colors.white;
  bool _isExporting = false;

  _EditablePostPhoto get _currentPhoto => _photos[_currentIndex];

  @override
  void initState() {
    super.initState();
    final List<String> initialPaths = [];
    if (widget.initialMediaPaths != null && widget.initialMediaPaths!.isNotEmpty) {
      initialPaths.addAll(
        widget.initialMediaPaths!.where((p) => p.trim().isNotEmpty),
      );
    } else if (widget.mediaPath != null && widget.mediaPath!.trim().isNotEmpty) {
      initialPaths.add(widget.mediaPath!.trim());
    }

    if (initialPaths.isNotEmpty) {
      for (int i = 0; i < initialPaths.length && i < _maxImages; i++) {
        _photos.add(
          _EditablePostPhoto(
            id: 'photo_${DateTime.now().microsecondsSinceEpoch}_$i',
            mediaPath: initialPaths[i],
            thumbnailBytes: i == 0 ? widget.thumbnailBytes : null,
          ),
        );
      }
    } else {
      _photos.add(
        _EditablePostPhoto(
          id: 'photo_${DateTime.now().microsecondsSinceEpoch}_0',
          mediaPath: widget.mediaPath,
          mockUrl: widget.mockUrl,
          thumbnailBytes: widget.thumbnailBytes,
        ),
      );
    }
  }

  @override
  void dispose() {
    _swipeFilterIndicatorTimer?.cancel();
    _audioPlayer?.stop();
    _audioPlayer?.dispose();
    _textController.dispose();
    super.dispose();
  }

  bool _hasPhotoEdits(_EditablePostPhoto photo) {
    final bool hasTransform = photo.canvasKey.currentState?.hasTransformChanged ?? false;
    return photo.cropPreset != CropAspectRatioPreset.original ||
        photo.isFitMode ||
        photo.activeColorFilter != null ||
        hasTransform;
  }

  Future<void> _exportCurrentPhotoIfNeeded() async {
    if (_photos.isEmpty) return;
    final photo = _currentPhoto;
    if (_hasPhotoEdits(photo)) {
      final croppedFile = await photo.canvasKey.currentState?.exportCroppedImage();
      if (croppedFile != null &&
          croppedFile.existsSync() &&
          croppedFile.lengthSync() > 100) {
        photo.exportedPath = croppedFile.path;
      }
    } else {
      photo.exportedPath = null;
    }
  }

  Future<void> _selectPhotoIndex(int index) async {
    if (index < 0 || index >= _photos.length || index == _currentIndex) return;
    HapticFeedback.selectionClick();
    await _exportCurrentPhotoIfNeeded();
    if (!mounted) return;
    setState(() {
      _currentIndex = index;
    });
  }

  Future<void> _pickMoreImages() async {
    final int remaining = _maxImages - _photos.length;
    if (remaining <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Maximum 10 photos allowed.')),
      );
      return;
    }

    await _exportCurrentPhotoIfNeeded();

    try {
      List<XFile> picked = [];
      if (remaining == 1) {
        final XFile? single = await _picker.pickImage(
          source: ImageSource.gallery,
          imageQuality: 85,
          maxWidth: 1440,
        );
        if (single != null) picked = [single];
      } else {
        picked = await _picker.pickMultiImage(
          imageQuality: 85,
          maxWidth: 1440,
          limit: remaining,
        );
      }

      if (picked.isEmpty || !mounted) return;

      final List<XFile> allowed = picked.take(remaining).toList();
      final int firstAddedIndex = _photos.length;
      setState(() {
        for (int i = 0; i < allowed.length; i++) {
          _photos.add(
            _EditablePostPhoto(
              id: 'photo_${DateTime.now().microsecondsSinceEpoch}_${_photos.length}_$i',
              mediaPath: allowed[i].path,
            ),
          );
        }
        _currentIndex = firstAddedIndex.clamp(0, _photos.length - 1);
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not pick photos: $e')),
      );
    }
  }

  void _removePhotoAt(int index) {
    if (_photos.length <= 1 || index < 0 || index >= _photos.length) return;
    HapticFeedback.lightImpact();
    setState(() {
      _photos.removeAt(index);
      if (_currentIndex >= _photos.length) {
        _currentIndex = _photos.length - 1;
      } else if (_currentIndex > index) {
        _currentIndex -= 1;
      }
    });
  }

  void _cycleFilterBySwipe(int direction) {
    final String activeName = _currentPhoto.selectedFilterName ?? 'Normal';
    final filters = PostFiltersData.allFilters;
    int currentIndex = filters.indexWhere((f) => f.name == activeName);
    if (currentIndex == -1) currentIndex = 0;
    final int nextIndex = (currentIndex + direction + filters.length) % filters.length;
    _applyFilter(filters[nextIndex]);
  }

  void _applyFilter(PostFilterItem item) {
    HapticFeedback.selectionClick();
    _swipeFilterIndicatorTimer?.cancel();
    setState(() {
      _currentPhoto.selectedFilterName = item.name;
      _currentPhoto.activeColorFilter = item.filter;
      _currentPhoto.exportedPath = null;
    });
  }

  void _openFiltersDialog() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return PostFiltersSheet(
          selectedFilterName: _currentPhoto.selectedFilterName,
          mediaPath: _currentPhoto.mediaPath,
          mockUrl: _currentPhoto.mockUrl,
          thumbnailBytes: _currentPhoto.thumbnailBytes,
          onSelectFilter: (item) {
            _applyFilter(item);
            Navigator.pop(context);
          },
        );
      },
    );
  }

  void _toggleCropMode() {
    setState(() {
      _isCropModeActive = !_isCropModeActive;
    });
  }

  void _setCropPreset(CropAspectRatioPreset preset) {
    HapticFeedback.selectionClick();
    setState(() {
      _currentPhoto.cropPreset = preset;
      _currentPhoto.exportedPath = null;
    });
  }

  void _openAudioDialog() {
    final bool wasPlayingBefore = _isPlayingAudio && _audioPlayer != null;
    if (wasPlayingBefore) {
      _audioPlayer?.pause().catchError((_) {});
    }

    showCommonMusicPickerBottomSheet(
      context: context,
      initialSelectedSong: _audioUrl != null && _audioUrl!.isNotEmpty
          ? {
              'audioName': _audioTitle ?? 'Selected Audio',
              'audioUrl': _audioUrl,
            }
          : null,
      onAudioSelected: (music) {
        final url = (music['audioUrl'] ?? music['url'] ?? music['mp3'] ?? '').toString();
        final title = (music['audioName'] ?? music['name'] ?? music['title'] ?? 'Original Audio').toString();

        if (url == _audioUrl && _audioPlayer != null) {
          setState(() {
            _isPlayingAudio = true;
          });
          _audioPlayer!.resume().catchError((e) {
            debugPrint("Error resuming editor audio: $e");
          });
          return;
        }

        _audioPlayer?.stop().catchError((_) {});
        setState(() {
          _audioTitle = title;
          _audioUrl = url;
          _isPlayingAudio = true;
        });

        if (url.isNotEmpty) {
          _playEditorTrack(url);
        }
      },
    ).then((_) {
      if (mounted && wasPlayingBefore && _audioUrl != null && _audioPlayer != null && _isPlayingAudio) {
        _audioPlayer!.resume().catchError((_) {});
      }
    });
  }

  Future<void> _playEditorTrack(String url) async {
    try {
      _audioPlayer ??= AudioPlayer();
      await _audioPlayer!.setReleaseMode(ReleaseMode.loop).catchError((_) {});

      String? cachedPath = AudioCacheManager.instance.getCachedFilePathSync(url);
      if (cachedPath == null) {
        cachedPath = await AudioCacheManager.instance.getCachedFilePath(url);
      }

      if (cachedPath != null && File(cachedPath).existsSync()) {
        await _audioPlayer!.play(DeviceFileSource(cachedPath)).catchError((e) {
          debugPrint("Error playing cached audio in editor: $e");
        });
      } else if (url.startsWith('http')) {
        await _audioPlayer!.play(UrlSource(url)).catchError((e) {
          debugPrint("Error streaming audio in editor: $e");
        });
        AudioCacheManager.instance.preCacheTrack(url);
      } else if (File(url).existsSync()) {
        await _audioPlayer!.play(DeviceFileSource(url)).catchError((e) {
          debugPrint("Error playing local audio in editor: $e");
        });
      }
    } catch (e) {
      debugPrint("Error in _playEditorTrack: $e");
    }
  }

  void _addTextOverlay() {
    if (_textController.text.trim().isEmpty) return;
    setState(() {
      _currentPhoto.textOverlays.add(
        PostTextOverlayModel(
          text: _textController.text.trim(),
          color: _selectedTextColor,
          position: const Offset(120, 280),
        ),
      );
      _textController.clear();
      _isEditingText = false;
    });
  }

  Future<void> _finishEditingPost() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);

    await _exportCurrentPhotoIfNeeded();
    for (int i = 0; i < _photos.length; i++) {
      final photo = _photos[i];
      if (photo.exportedPath == null && _hasPhotoEdits(photo)) {
        if (_currentIndex != i && mounted) {
          setState(() => _currentIndex = i);
          await WidgetsBinding.instance.endOfFrame;
        }
        final croppedFile = await photo.canvasKey.currentState?.exportCroppedImage();
        if (croppedFile != null &&
            croppedFile.existsSync() &&
            croppedFile.lengthSync() > 100) {
          photo.exportedPath = croppedFile.path;
        }
      }
    }

    final List<String> finalImagePaths = _photos
        .map((p) => p.displayPath)
        .where((path) => path.isNotEmpty)
        .toList();

    final String primaryPath = finalImagePaths.isNotEmpty
        ? finalImagePaths.first
        : (widget.mediaPath ?? widget.mockUrl ?? '');

    _audioPlayer?.stop();

    if (!mounted) return;
    setState(() => _isExporting = false);

    if (widget.returnEditedResult) {
      Navigator.of(context).pop(primaryPath);
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => PublishPostScreen(
          mediaPath: primaryPath,
          initialImages: finalImagePaths.isNotEmpty ? finalImagePaths : [primaryPath],
          musicUrl: _audioUrl,
          musicName: _audioTitle,
          filterName: _currentPhoto.selectedFilterName,
        ),
      ),
    );
  }

  Widget _buildToolButton(IconData icon, String label, {bool isActive = false, VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: isActive ? const Color(0xFF007AFF) : Colors.black.withOpacity(0.55),
              shape: BoxShape.circle,
              border: Border.all(
                color: isActive ? Colors.white : Colors.white24,
                width: 1.2,
              ),
            ),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              color: isActive ? const Color(0xFF60A5FA) : Colors.white,
              fontSize: 11,
              fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCropRatioSelector() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.8),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white24, width: 1.0),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: CropAspectRatioPreset.values.map((preset) {
          final isSelected = _currentPhoto.cropPreset == preset;
          return GestureDetector(
            onTap: () => _setCropPreset(preset),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isSelected ? const Color(0xFF007AFF) : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(preset.icon, color: isSelected ? Colors.white : Colors.white70, size: 16),
                  const SizedBox(width: 4),
                  Text(
                    preset.label,
                    style: TextStyle(
                      color: isSelected ? Colors.white : Colors.white70,
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList()
          ..add(
            GestureDetector(
              onTap: () {
                _currentPhoto.canvasKey.currentState?.resetTransform();
                setState(() {
                  _currentPhoto.cropPreset = CropAspectRatioPreset.original;
                  _currentPhoto.exportedPath = null;
                  _isCropModeActive = false;
                });
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: const Icon(Icons.refresh_rounded, color: Colors.white70, size: 18),
              ),
            ),
          ),
      ),
    );
  }

  Widget _buildThumbImage(_EditablePostPhoto photo) {
    final String path = photo.displayPath;
    if (path.isNotEmpty && !path.startsWith('http') && File(path).existsSync()) {
      return Image.file(
        File(path),
        fit: BoxFit.cover,
        width: 58,
        height: 58,
      );
    } else if (photo.thumbnailBytes != null) {
      return Image.memory(
        photo.thumbnailBytes!,
        fit: BoxFit.cover,
        width: 58,
        height: 58,
      );
    } else if (path.startsWith('http')) {
      return Image.network(
        path,
        fit: BoxFit.cover,
        width: 58,
        height: 58,
      );
    }
    return const ColoredBox(
      color: Color(0xFF2C2C2E),
      child: Icon(Icons.image_outlined, color: Colors.white54, size: 20),
    );
  }

  Widget _buildEditorPhotoStrip() {
    final bool canAddMore = _photos.length < _maxImages;

    return SizedBox(
      height: 60,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            ...List.generate(_photos.length, (index) {
              final photo = _photos[index];
              final bool isSelected = index == _currentIndex;
              return Padding(
                key: ValueKey<String>(photo.id),
                padding: const EdgeInsets.only(right: 10),
                child: GestureDetector(
                  onTap: () => _selectPhotoIndex(index),
                  child: Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected
                            ? const Color(0xFF0A7AFF)
                            : Colors.white24,
                        width: isSelected ? 2.2 : 1.0,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ColorFiltered(
                            colorFilter: photo.activeColorFilter ??
                                const ColorFilter.mode(
                                  Colors.transparent,
                                  BlendMode.dst,
                                ),
                            child: _buildThumbImage(photo),
                          ),
                          if (index == 0)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                color: Colors.black.withOpacity(0.65),
                                alignment: Alignment.center,
                                child: const Text(
                                  'Cover',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          if (_photos.length > 1)
                            Positioned(
                              top: 3,
                              right: 3,
                              child: GestureDetector(
                                onTap: () => _removePhotoAt(index),
                                child: Container(
                                  width: 18,
                                  height: 18,
                                  decoration: BoxDecoration(
                                    color: Colors.black.withOpacity(0.7),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.close_rounded,
                                    color: Colors.white,
                                    size: 12,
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
            }),
            if (canAddMore)
              GestureDetector(
                onTap: _pickMoreImages,
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.65),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white38,
                      width: 1.2,
                    ),
                  ),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.add_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                      SizedBox(height: 1),
                      Text(
                        'Add',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // ── 1. Photo Crop Canvases (IndexedStack keeps each photo's zoom/pan alive) ──
            Positioned(
              top: 62,
              bottom: 200,
              left: 0,
              right: 0,
              child: IndexedStack(
                index: _currentIndex,
                children: _photos.map((photo) {
                  return PhotoCropCanvas(
                    key: photo.canvasKey,
                    mediaPath: photo.mediaPath,
                    mockUrl: photo.mockUrl,
                    thumbnailBytes: photo.thumbnailBytes,
                    activeColorFilter: photo.activeColorFilter,
                    cropPreset: photo.cropPreset,
                    isFitMode: photo.isFitMode,
                    isCropModeActive: _isCropModeActive,
                    onSwipeFilter: _cycleFilterBySwipe,
                  );
                }).toList(),
              ),
            ),

            // ── 2. Text Overlays Layer for Current Photo ──
            if (_currentPhoto.textOverlays.isNotEmpty)
              Positioned.fill(
                child: PostTextOverlayLayer(
                  textOverlays: _currentPhoto.textOverlays,
                  onUpdatePosition: (index, newPos) {
                    setState(() {
                      _currentPhoto.textOverlays[index].position = newPos;
                    });
                  },
                ),
              ),

            // ── 3. Top Navigation Bar: Back, Music Selector & Photo Counter ──
            Positioned(
              top: 16,
              left: 16,
              right: 16,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.6),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white24, width: 1),
                      ),
                      child: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
                    ),
                  ),

                  // Music Pill Button
                  GestureDetector(
                    onTap: _openAudioDialog,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.6),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white24, width: 1),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.music_note_rounded, color: Colors.white, size: 16),
                          const SizedBox(width: 6),
                          Text(
                            _audioTitle ?? 'Explore audio',
                            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.chevron_right, color: Colors.white70, size: 18),
                        ],
                      ),
                    ),
                  ),

                  if (_photos.length > 1)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.6),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: Colors.white24, width: 1),
                      ),
                      child: Text(
                        '${_currentIndex + 1}/${_photos.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  else
                    const SizedBox(width: 38),
                ],
              ),
            ),

            // ── 4. Bottom Controls Stack (Crop Ratio Bar, Tool Buttons, Thumbnail Strip + Add, Bottom Bar) ──
            Positioned(
              bottom: 16,
              left: 0,
              right: 0,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_isCropModeActive)
                    Center(
                      child: _buildCropRatioSelector(),
                    ),

                  // Tool Action Buttons (Audio, Crop, Text, Filter, Fit)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildToolButton(
                          Icons.music_note_rounded,
                          'Audio',
                          isActive: _audioUrl != null && _audioUrl!.isNotEmpty,
                          onTap: _openAudioDialog,
                        ),
                        const SizedBox(width: 24),
                        _buildToolButton(
                          Icons.crop_rounded,
                          'Crop',
                          isActive: _isCropModeActive,
                          onTap: _toggleCropMode,
                        ),
                        const SizedBox(width: 24),
                        _buildToolButton(
                          Icons.text_fields_rounded,
                          'Text',
                          onTap: () => setState(() => _isEditingText = true),
                        ),
                        const SizedBox(width: 24),
                        _buildToolButton(
                          Icons.color_lens_outlined,
                          'Filter',
                          onTap: _openFiltersDialog,
                        ),
                        const SizedBox(width: 24),
                        _buildToolButton(
                          Icons.aspect_ratio_rounded,
                          'Fit',
                          isActive: _currentPhoto.isFitMode,
                          onTap: () {
                            setState(() {
                              _currentPhoto.isFitMode = !_currentPhoto.isFitMode;
                              if (_currentPhoto.isFitMode) {
                                _currentPhoto.cropPreset = CropAspectRatioPreset.original;
                                _isCropModeActive = false;
                              }
                            });
                          },
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Multi-photo Thumbnail Strip + "+ Add" tile
                  _buildEditorPhotoStrip(),

                  const SizedBox(height: 12),

                  // Bottom Navigation Bar: Edit photo & Next
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        GestureDetector(
                          onTap: _toggleCropMode,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1C1C1E),
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: Colors.white24, width: 0.8),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.crop_rounded, color: Colors.white, size: 16),
                                SizedBox(width: 6),
                                Text(
                                  'Edit photo',
                                  style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                        ),

                        GestureDetector(
                          onTap: _finishEditingPost,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFF007AFF),
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_isExporting) ...[
                                  const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                Text(
                                  _photos.length > 1 ? 'Next (${_photos.length})' : 'Next',
                                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(width: 6),
                                const Icon(Icons.arrow_forward, color: Colors.white, size: 16),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // ── 5. Text Input Editor Overlay ──
            if (_isEditingText)
              Positioned.fill(
                child: Container(
                  color: Colors.black.withOpacity(0.85),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton(
                            onPressed: () => setState(() => _isEditingText = false),
                            child: const Text('Cancel', style: TextStyle(color: Colors.white, fontSize: 16)),
                          ),
                          TextButton(
                            onPressed: _addTextOverlay,
                            child: const Text('Done', style: TextStyle(color: Color(0xFF007AFF), fontSize: 16, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                      const Spacer(),
                      TextField(
                        controller: _textController,
                        autofocus: true,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: _selectedTextColor, fontSize: 28, fontWeight: FontWeight.bold),
                        decoration: const InputDecoration(
                          hintText: 'Type something...',
                          hintStyle: TextStyle(color: Colors.white54),
                          border: InputBorder.none,
                        ),
                      ),
                      const Spacer(),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Colors.white,
                          Colors.black,
                          Colors.red,
                          Colors.yellow,
                          Colors.green,
                          Colors.blue,
                          Colors.purple,
                          Colors.orange,
                        ].map((color) {
                          final isSelected = _selectedTextColor == color;
                          return GestureDetector(
                            onTap: () => setState(() => _selectedTextColor = color),
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 6),
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isSelected ? Colors.white : Colors.white24,
                                  width: isSelected ? 3 : 1,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
