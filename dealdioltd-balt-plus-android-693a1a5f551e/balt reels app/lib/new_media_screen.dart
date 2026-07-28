import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'edit_reel_screen.dart';
import 'instagram_camera_screen.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:path_provider/path_provider.dart';

class NewMediaScreen extends StatefulWidget {
  const NewMediaScreen({super.key});

  @override
  State<NewMediaScreen> createState() => _NewMediaScreenState();
}

class _NewMediaScreenState extends State<NewMediaScreen> {
  String _activeMode = 'REEL'; // 'POST' or 'REEL'
  bool _isMultipleSelect = false;
  final List<int> _selectedIndices = [];
  List<AssetEntity> _assets = [];
  bool _hasPermission = false;

  @override
  void initState() {
    super.initState();
    _requestAssets();
  }

  Future<void> _requestAssets() async {
    try {
      final PermissionState ps = await PhotoManager.requestPermissionExtend();
      if (ps.isAuth) {
        setState(() {
          _hasPermission = true;
        });
        final List<AssetPathEntity> paths = await PhotoManager.getAssetPathList(
          type: _activeMode == 'REEL' ? RequestType.video : RequestType.image,
        );
        if (paths.isNotEmpty) {
          final List<AssetEntity> assets = await paths[0].getAssetListRange(start: 0, end: 80);
          setState(() {
            _assets = assets;
          });
        } else {
          setState(() {
            _assets = [];
          });
        }
      } else {
        setState(() {
          _hasPermission = false;
          _assets = [];
        });
      }
    } catch (e) {
      print('Error loading assets: $e');
    }
  }

  String _formatDurationSeconds(int seconds) {
    final int m = seconds ~/ 60;
    final int s = seconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  // Mock Gallery data
  final List<Map<String, dynamic>> _mockGalleryData = [
    {
      'type': 'camera', // First item is camera trigger
    },
    {
      'type': 'image',
      'url': 'https://images.unsplash.com/photo-1517841905240-472988babdf9?w=500',
    },
    {
      'type': 'video',
      'duration': '0:05',
      'url': 'https://images.unsplash.com/photo-1534447677768-be436bb09401?w=500',
    },
    {
      'type': 'video',
      'duration': '0:07',
      'url': 'https://images.unsplash.com/photo-1506744038136-46273834b3fb?w=500',
    },
    {
      'type': 'image',
      'url': 'https://images.unsplash.com/photo-1539571696357-5a69c17a67c6?w=500',
    },
    {
      'type': 'image',
      'url': 'https://images.unsplash.com/photo-1494790108377-be9c29b29330?w=500',
    },
    {
      'type': 'video',
      'duration': '0:12',
      'url': 'https://images.unsplash.com/photo-1501854140801-50d01698950b?w=500',
    },
    {
      'type': 'image',
      'url': 'https://images.unsplash.com/photo-1524504388940-b1c1722653e1?w=500',
    },
    {
      'type': 'image',
      'url': 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=500',
    },
    {
      'type': 'video',
      'duration': '0:15',
      'url': 'https://images.unsplash.com/photo-1447752875215-b2761acb3c5d?w=500',
    },
    {
      'type': 'image',
      'url': 'https://images.unsplash.com/photo-1470071459604-3b5ec3a7fe05?w=500',
    },
    {
      'type': 'image',
      'url': 'https://images.unsplash.com/photo-1500648767791-00dcc994a43e?w=500',
    },
  ];

  final ImagePicker _picker = ImagePicker();

  Future<void> _pickFromStorage() async {
    try {
      if (_activeMode == 'REEL') {
        final XFile? video = await _picker.pickVideo(source: ImageSource.gallery);
        if (video != null && mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => EditReelScreen(
                isVideo: true,
                mediaPath: video.path,
              ),
            ),
          );
        }
      } else {
        final XFile? image = await _picker.pickImage(source: ImageSource.gallery);
        if (image != null && mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => EditReelScreen(
                isVideo: false,
                mediaPath: image.path,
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
        builder: (context) => const InstagramCameraScreen(),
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
          drafts = json.decode(content);
        }
      }

      if (!mounted) return;

      showModalBottomSheet(
        context: context,
        backgroundColor: const Color(0xFF1C1C1E),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (context) {
          return Container(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Saved Drafts',
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white70),
                      onPressed: () => Navigator.pop(context),
                    )
                  ],
                ),
                const SizedBox(height: 16),
                if (drafts.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(
                      child: Text(
                        'No saved drafts yet.',
                        style: TextStyle(color: Colors.white30, fontSize: 14),
                      ),
                    ),
                  )
                else
                  Expanded(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: drafts.length,
                      itemBuilder: (context, idx) {
                        final draft = drafts[idx] as Map<String, dynamic>;
                        final dateStr = draft['dateCreated'] != null
                            ? DateTime.parse(draft['dateCreated']).toLocal().toString().substring(0, 16)
                            : 'Unknown Date';
                        final clipsCount = (draft['videoClips'] as List?)?.length ?? 0;
                        final textCount = (draft['textClips'] as List?)?.length ?? 0;
                        final audioCount = (draft['audioClips'] as List?)?.length ?? 0;

                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.05),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            title: Text(
                              'Draft: $dateStr',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4.0),
                              child: Text(
                                '$clipsCount Clips • $audioCount Audio • $textCount Text',
                                style: const TextStyle(color: Colors.white60, fontSize: 12),
                              ),
                            ),
                            trailing: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF007AFF),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                              ),
                              onPressed: () {
                                Navigator.pop(context); // Close bottom sheet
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
                              },
                              child: const Text('Open', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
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
    } catch (e) {
      print('Error opening drafts: $e');
    }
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

  void _navigateToDetailsScreen(Map<String, dynamic> item) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => EditReelScreen(
          isVideo: _activeMode == 'REEL',
          mockUrl: _activeMode == 'REEL'
              ? 'https://vjs.zencdn.net/v/oceans.mp4'
              : item['url'],
        ),
      ),
    );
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
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;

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
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
                        onPressed: () => Navigator.pop(context),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                      Text(
                        _activeMode == 'REEL' ? 'New reel' : 'New post',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.settings_outlined, color: Colors.white, size: 26),
                        onPressed: () {},
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ],
                  ),
                ),

                // 2. Drafts & Templates Row (Only visible in REEL mode)
                if (_activeMode == 'REEL')
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: _showDraftsSheet,
                            icon: const Icon(Icons.grid_view_rounded, size: 18),
                            label: const Text('Drafts'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1C1C1E),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              elevation: 0,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () {},
                            icon: const Icon(Icons.copy_rounded, size: 18),
                            label: const Text('Templates'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1C1C1E),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              elevation: 0,
                            ),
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
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            _isMultipleSelect = !_isMultipleSelect;
                            _selectedIndices.clear();
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: _isMultipleSelect ? const Color(0xFF3A3A3C) : const Color(0xFF1C1C1E),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.filter_none_rounded,
                                color: _isMultipleSelect ? Colors.blue : Colors.white,
                                size: 14,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Select',
                                style: TextStyle(
                                  color: _isMultipleSelect ? Colors.blue : Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // 4. Media Grid
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 1,
                      mainAxisSpacing: 1,
                    ),
                    itemCount: _assets.isNotEmpty ? _assets.length + 1 : _mockGalleryData.length,
                    itemBuilder: (context, index) {
                      final bool isSelected = _selectedIndices.contains(index);

                      // If we have actual assets loaded from storage
                      if (_assets.isNotEmpty) {
                        if (index == 0) {
                          // Camera Tile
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

                        final AssetEntity entity = _assets[index - 1];

                        return GestureDetector(
                          onTap: () => _handleAssetTap(entity, index),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              FutureBuilder<dynamic>(
                                future: entity.thumbnailData,
                                builder: (context, snap) {
                                  if (snap.connectionState == ConnectionState.done && snap.data != null) {
                                    return Image.memory(
                                      snap.data as dynamic,
                                      fit: BoxFit.cover,
                                    );
                                  }
                                  return Container(
                                    color: const Color(0xFF1C1C1E),
                                    child: const Center(
                                      child: SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 1.5,
                                          valueColor: AlwaysStoppedAnimation<Color>(Colors.white24),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                              if (isSelected) Container(color: Colors.black26),
                              if (entity.type == AssetType.video)
                                Positioned(
                                  bottom: 6,
                                  right: 6,
                                  child: Text(
                                    _formatDurationSeconds(entity.duration),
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
                      }

                      // Fallback: If no real assets loaded (mock grid)
                      final item = _mockGalleryData[index];

                      if (item['type'] == 'camera') {
                        return GestureDetector(
                          onTap: () => _handleItemTap(index, item),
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

                      return GestureDetector(
                        onTap: () => _handleItemTap(index, item),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.network(
                              item['url'],
                              fit: BoxFit.cover,
                            ),
                            if (isSelected) Container(color: Colors.black26),
                            if (item['type'] == 'video')
                              Positioned(
                                bottom: 6,
                                right: 6,
                                child: Text(
                                  item['duration'],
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

            // 5. Bottom Segmented Selector Pill (POST / REEL)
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

  Widget _buildModeButton(String mode) {
    final bool isActive = _activeMode == mode;
    return GestureDetector(
      onTap: () {
        setState(() {
          _activeMode = mode;
          _selectedIndices.clear();
        });
        _requestAssets();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? Colors.white.withOpacity(0.08) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          mode,
          style: TextStyle(
            color: isActive ? Colors.white : Colors.white70,
            fontSize: 13,
            fontWeight: isActive ? FontWeight.w900 : FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
      ),
    );
  }
}
