import 'dart:io';
import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:audioplayers/audioplayers.dart';
import '../publish_reel_screen.dart';
import '../music_picker_bottom_sheet.dart';
import '../audio_cache_manager.dart';
import 'models/crop_aspect_ratio.dart';
import 'widgets/photo_crop_canvas.dart';
import 'widgets/post_filters_sheet.dart';
import 'widgets/post_text_overlay_layer.dart';

class EditPostScreen extends StatefulWidget {
  final String? mediaPath;
  final String? mockUrl;
  final Uint8List? thumbnailBytes;

  const EditPostScreen({
    super.key,
    this.mediaPath,
    this.mockUrl,
    this.thumbnailBytes,
  });

  @override
  State<EditPostScreen> createState() => _EditPostScreenState();
}

class _EditPostScreenState extends State<EditPostScreen> {
  final GlobalKey<PhotoCropCanvasState> _canvasKey = GlobalKey<PhotoCropCanvasState>();

  String? _selectedFilterName;
  ColorFilter? _activeColorFilter;
  bool _isFitMode = false;
  bool _isCropModeActive = false;
  CropAspectRatioPreset _cropPreset = CropAspectRatioPreset.original;

  bool _showSwipeFilterIndicator = false;
  Timer? _swipeFilterIndicatorTimer;

  // Audio state
  String? _audioTitle;
  String? _audioUrl;
  AudioPlayer? _audioPlayer;
  bool _isPlayingAudio = false;

  // Text overlay state
  final List<PostTextOverlayModel> _textOverlays = [];
  bool _isEditingText = false;
  final TextEditingController _textController = TextEditingController();
  Color _selectedTextColor = Colors.white;
  bool _isExporting = false;

  @override
  void dispose() {
    _swipeFilterIndicatorTimer?.cancel();
    _audioPlayer?.stop();
    _audioPlayer?.dispose();
    _textController.dispose();
    super.dispose();
  }

  void _cycleFilterBySwipe(int direction) {
    final String activeName = _selectedFilterName ?? 'Normal';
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
      _selectedFilterName = item.name;
      _activeColorFilter = item.filter;
      _showSwipeFilterIndicator = true;
    });
    _swipeFilterIndicatorTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) {
        setState(() {
          _showSwipeFilterIndicator = false;
        });
      }
    });
  }

  void _openFiltersDialog() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return PostFiltersSheet(
          selectedFilterName: _selectedFilterName,
          mediaPath: widget.mediaPath,
          mockUrl: widget.mockUrl,
          thumbnailBytes: widget.thumbnailBytes,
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
      if (_isCropModeActive && _cropPreset == CropAspectRatioPreset.original) {
        _cropPreset = CropAspectRatioPreset.square; // Default to Instagram 1:1 on crop
      }
    });
  }

  void _setCropPreset(CropAspectRatioPreset preset) {
    HapticFeedback.selectionClick();
    setState(() {
      _cropPreset = preset;
    });
  }

  void _openAudioDialog() {
    // 1. Avoid simultaneous picker and editor playback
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

        // Avoid stopping and restarting the same track unnecessarily if re-confirming currently selected song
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
      // Re-resume editor audio if dismissed without selecting a different song
      if (mounted && wasPlayingBefore && _audioUrl != null && _audioPlayer != null && _isPlayingAudio) {
        _audioPlayer!.resume().catchError((_) {});
      }
    });
  }

  Future<void> _playEditorTrack(String url) async {
    try {
      _audioPlayer ??= AudioPlayer();
      // Configure loop before playback begins
      await _audioPlayer!.setReleaseMode(ReleaseMode.loop).catchError((_) {});

      // Use local or cached audio file if available for instant 0ms playback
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
      _textOverlays.add(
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

    String finalImagePath = widget.mediaPath ?? widget.mockUrl ?? '';

    // If cropped or rotated, capture cropped image from canvas
    if (_cropPreset != CropAspectRatioPreset.original || _isFitMode) {
      final croppedFile = await _canvasKey.currentState?.exportCroppedImage();
      if (croppedFile != null && croppedFile.existsSync() && croppedFile.lengthSync() > 100) {
        finalImagePath = croppedFile.path;
      }
    }

    _audioPlayer?.stop();

    if (!mounted) return;
    setState(() => _isExporting = false);

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => PublishReelScreen(
          mediaPath: finalImagePath,
          isVideo: false,
          isPostMode: true,
          audioUrl: _audioUrl,
          audioTitle: _audioTitle,
          filterName: _selectedFilterName,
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
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.8),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white24, width: 1.0),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: CropAspectRatioPreset.values.map((preset) {
          final isSelected = _cropPreset == preset;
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
                _canvasKey.currentState?.resetTransform();
                setState(() {
                  _cropPreset = CropAspectRatioPreset.original;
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            // ── 1. Photo Crop Canvas with 3x3 Grid Overlay ──
            Positioned.fill(
              child: PhotoCropCanvas(
                key: _canvasKey,
                mediaPath: widget.mediaPath,
                mockUrl: widget.mockUrl,
                thumbnailBytes: widget.thumbnailBytes,
                activeColorFilter: _activeColorFilter,
                cropPreset: _cropPreset,
                isFitMode: _isFitMode,
                isCropModeActive: _isCropModeActive,
                onSwipeFilter: _cycleFilterBySwipe,
              ),
            ),



            // ── 3. Text Overlays Layer ──
            PostTextOverlayLayer(
              textOverlays: _textOverlays,
              onUpdatePosition: (index, newPos) {
                setState(() {
                  _textOverlays[index].position = newPos;
                });
              },
            ),

            // ── 4. Top Navigation Bar: Back & Music Selector ──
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
                  const SizedBox(width: 38), // spacer balance
                ],
              ),
            ),

            // ── 5. Crop Aspect Ratio Bar (when crop mode is toggled) ──
            if (_isCropModeActive)
              Positioned(
                bottom: 140,
                left: 0,
                right: 0,
                child: Center(
                  child: _buildCropRatioSelector(),
                ),
              ),

            // ── 6. Tool Action Buttons (Audio, Crop, Text, Filter, Fit) ──
            Positioned(
              bottom: 80,
              left: 0,
              right: 0,
              child: SingleChildScrollView(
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
                    _buildToolButton(Icons.text_fields_rounded, 'Text', onTap: () => setState(() => _isEditingText = true)),
                    const SizedBox(width: 24),
                    _buildToolButton(Icons.color_lens_outlined, 'Filter', onTap: _openFiltersDialog),
                    const SizedBox(width: 24),
                    _buildToolButton(
                      Icons.aspect_ratio_rounded,
                      'Fit',
                      isActive: _isFitMode,
                      onTap: () {
                        setState(() {
                          _isFitMode = !_isFitMode;
                          if (_isFitMode) {
                            _cropPreset = CropAspectRatioPreset.original;
                            _isCropModeActive = false;
                          }
                        });
                      },
                    ),
                  ],
                ),
              ),
            ),

            // ── 7. Bottom Navigation Bar: Edit photo & Next ──
            Positioned(
              bottom: 16,
              left: 16,
              right: 16,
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
                          const Text(
                            'Next',
                            style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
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

            // ── 8. Text Input Editor Overlay ──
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
                      // Color selection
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
