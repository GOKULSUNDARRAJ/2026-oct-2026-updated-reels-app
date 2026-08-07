import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'edit_reel_screen.dart';
import 'instagram_camera_screen.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'login_screen.dart';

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
  bool _isShopOwner = false;

  @override
  void initState() {
    super.initState();
    _checkRole();
    _requestAssets();
  }

  Future<void> _checkRole() async {
    final prefs = await SharedPreferences.getInstance();
    final role = prefs.getString('userRole');
    if (role == 'shopowner') {
      setState(() {
        _isShopOwner = true;
      });
    }
  }

  Future<void> _requestAssets() async {
    try {
      final PermissionState ps = await PhotoManager.requestPermissionExtend();
      if (ps.isAuth) {
        setState(() {
          _hasPermission = true;
        });
        final List<AssetPathEntity> paths = await PhotoManager.getAssetPathList(
          type: _activeMode == 'REEL' ? RequestType.all : RequestType.image,
        );
        debugPrint("PHOTO_MANAGER: activeMode=$_activeMode, pathsCount=${paths.length}");
        if (paths.isNotEmpty) {
          List<AssetEntity> allAssets = [];
          for (var path in paths) {
            try {
              final List<AssetEntity> assets = await path.getAssetListRange(start: 0, end: 80);
              allAssets.addAll(assets);
            } catch (pathErr) {
              debugPrint("PHOTO_MANAGER_PATH_ERROR: $pathErr");
            }
          }
          final seenIds = <String>{};
          allAssets = allAssets.where((asset) => seenIds.add(asset.id)).toList();
          allAssets.sort((a, b) => b.createDateTime.compareTo(a.createDateTime));

          debugPrint("PHOTO_MANAGER: mergedAssetsCount=${allAssets.length}");
          setState(() {
            _assets = allAssets;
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
        builder: (context) => InstagramCameraScreen(initialMode: _activeMode),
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

  void _showTemplatesSheet() {
    final List<Map<String, dynamic>> templates = [
      {
        'title': 'ASMR Cooking Tutorial 🍳',
        'description': 'Aesthetic vintage food tutorial with custom text cues.',
        'cover': 'https://images.unsplash.com/photo-1546069901-ba9599a7e63c?w=400',
        'selectedFilterName': 'Vintage',
        'isVideo': true,
        'videoClips': [
          {
            'id': 'clip_1',
            'mockUrl': 'https://media.w3.org/2010/05/sintel/trailer_hd.mp4',
            'sourceDurationMs': 4000,
            'trimStartMs': 0,
            'trimEndMs': 4000,
            'speed': 1.0,
            'isFitMode': false,
            'volume': 0.8,
            'filterName': 'Vintage',
          },
          {
            'id': 'clip_2',
            'mockUrl': 'https://media.w3.org/2010/05/sintel/trailer_hd.mp4',
            'sourceDurationMs': 3000,
            'trimStartMs': 0,
            'trimEndMs': 3000,
            'speed': 1.0,
            'isFitMode': false,
            'volume': 0.8,
            'filterName': 'Vintage',
          }
        ],
        'audioClips': [
          {
            'id': 'audio_1',
            'audioName': 'Aesthetic ASMR Beats',
            'artistName': 'Foodie Sound FX',
            'imageUrl': 'https://images.unsplash.com/photo-1546069901-ba9599a7e63c?w=150',
            'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3',
            'startTimeMs': 0,
            'sourceDurationMs': 120000,
            'trimStartMs': 0,
            'durationMs': 7000,
            'volume': 1.0,
            'isVoiceover': false,
          }
        ],
        'textClips': [
          {
            'id': 'text_1',
            'text': 'Easy Prep 🔪',
            'startTimeMs': 0,
            'durationMs': 3000,
            'colorValue': 0xFFFFFFFF,
            'fontSize': 28.0,
            'positionX': 0.5,
            'positionY': 0.7,
            'alignmentIndex': 1,
            'hasBackground': true,
          },
          {
            'id': 'text_2',
            'text': 'Sizzle Time! 🔥',
            'startTimeMs': 4000,
            'durationMs': 3000,
            'colorValue': 0xFFFFFFFF,
            'fontSize': 28.0,
            'positionX': 0.5,
            'positionY': 0.7,
            'alignmentIndex': 1,
            'hasBackground': true,
          }
        ],
      },
      {
        'title': 'Cozy Café Vlog ☕',
        'description': 'Warm aesthetics, soft lighting, and chill coffee vibes.',
        'cover': 'https://images.unsplash.com/photo-1509042239860-f550ce710b93?w=400',
        'selectedFilterName': 'Warm',
        'isVideo': true,
        'videoClips': [
          {
            'id': 'clip_1',
            'mockUrl': 'https://media.w3.org/2010/05/sintel/trailer_hd.mp4',
            'sourceDurationMs': 5000,
            'trimStartMs': 0,
            'trimEndMs': 5000,
            'speed': 0.9,
            'isFitMode': false,
            'volume': 0.5,
            'filterName': 'Warm',
          }
        ],
        'audioClips': [
          {
            'id': 'audio_1',
            'audioName': 'Lo-Fi Morning Coffee',
            'artistName': 'Chill Cafe Beats',
            'imageUrl': 'https://images.unsplash.com/photo-1509042239860-f550ce710b93?w=150',
            'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-2.mp3',
            'startTimeMs': 0,
            'sourceDurationMs': 150000,
            'trimStartMs': 10000,
            'durationMs': 5000,
            'volume': 0.9,
            'isVoiceover': false,
          }
        ],
        'textClips': [
          {
            'id': 'text_1',
            'text': 'Morning Coffee Run ☕',
            'startTimeMs': 500,
            'durationMs': 3500,
            'colorValue': 0xFFFFFFFF,
            'fontSize': 26.0,
            'positionX': 0.5,
            'positionY': 0.8,
            'alignmentIndex': 1,
            'hasBackground': true,
          }
        ],
      },
      {
        'title': 'AI Delicious Feast 🍔',
        'description': 'Boosts food colors automatically for a mouth-watering look!',
        'cover': 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=400',
        'selectedFilterName': 'AI Delicious 🍔',
        'isVideo': true,
        'videoClips': [
          {
            'id': 'clip_1',
            'mockUrl': 'https://media.w3.org/2010/05/sintel/trailer_hd.mp4',
            'sourceDurationMs': 6000,
            'trimStartMs': 0,
            'trimEndMs': 6000,
            'speed': 1.0,
            'isFitMode': false,
            'volume': 0.8,
            'filterName': 'AI Delicious 🍔',
          }
        ],
        'audioClips': [
          {
            'id': 'audio_1',
            'audioName': 'Upbeat Food Street',
            'artistName': 'Party Grooves',
            'imageUrl': 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150',
            'audioUrl': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-3.mp3',
            'startTimeMs': 0,
            'sourceDurationMs': 180000,
            'trimStartMs': 5000,
            'durationMs': 6000,
            'volume': 1.0,
            'isVoiceover': false,
          }
        ],
        'textClips': [
          {
            'id': 'text_1',
            'text': 'AI Delicious Enabled 🍔',
            'startTimeMs': 500,
            'durationMs': 5000,
            'colorValue': 0xFFFFE082,
            'fontSize': 28.0,
            'positionX': 0.5,
            'positionY': 0.75,
            'alignmentIndex': 1,
            'hasBackground': true,
          }
        ],
      }
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Food Reels Templates',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
              ),
              const SizedBox(height: 15),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: templates.length,
                  itemBuilder: (context, idx) {
                    final t = templates[idx];
                    return Card(
                      color: const Color(0xFF2C2C2E),
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      child: ListTile(
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.network(
                            t['cover'],
                            width: 50,
                            height: 50,
                            fit: BoxFit.cover,
                          ),
                        ),
                        title: Text(
                          t['title'],
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          t['description'],
                          style: const TextStyle(color: Colors.white60, fontSize: 12),
                        ),
                        trailing: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF007AFF),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          onPressed: () {
                            Navigator.pop(context); // Close bottom sheet
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => EditReelScreen(
                                  isVideo: true,
                                  initialDraft: t,
                                ),
                              ),
                            );
                          },
                          child: const Text('Use', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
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
               ? 'https://media.w3.org/2010/05/sintel/trailer_hd.mp4'
               : (item['url'] ?? ''),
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
              isVideo: _activeMode == 'POST' ? false : (asset.type == AssetType.video),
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
    final List<Map<String, dynamic>> displayItems = [];
    
    // Always add camera first
    displayItems.add({'type': 'camera'});
    
    if (_assets.isNotEmpty) {
      // Add real assets
      for (var asset in _assets) {
        displayItems.add({
          'type': asset.type == AssetType.video ? 'video' : 'image',
          'asset': asset,
          'url': '',
          'duration': asset.type == AssetType.video ? _formatDurationSeconds(asset.duration) : '',
        });
      }
      
      // If we are in REEL mode, and the real gallery has NO videos, let's inject the mock videos so the user can test!
      final bool hasRealVideo = _assets.any((asset) => asset.type == AssetType.video);
      if (_activeMode == 'REEL' && !hasRealVideo) {
        for (var mockItem in _mockGalleryData) {
          if (mockItem['type'] == 'video') {
            displayItems.add(mockItem);
          }
        }
      }
    } else {
      // Use mock fallback
      for (var mockItem in _mockGalleryData) {
        if (mockItem['type'] == 'camera') continue;
        if (_activeMode == 'POST' && mockItem['type'] != 'image') continue;
        displayItems.add(mockItem);
      }
    }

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
                        icon: Icon(_isShopOwner ? Icons.logout_rounded : Icons.close_rounded, color: Colors.white, size: 28),
                        onPressed: () async {
                          if (_isShopOwner) {
                            final prefs = await SharedPreferences.getInstance();
                            await prefs.clear();
                            if (!mounted) return;
                            Navigator.pushAndRemoveUntil(
                              context,
                              MaterialPageRoute(builder: (_) => const LoginScreen()),
                              (route) => false,
                            );
                          } else {
                            Navigator.pop(context);
                          }
                        },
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
                            onPressed: _showTemplatesSheet,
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

                      final AssetEntity? entity = item['asset'];

                      return GestureDetector(
                        onTap: () {
                          if (entity != null) {
                            _handleAssetTap(entity, index);
                          } else {
                            _handleItemTap(index, item);
                          }
                        },
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (entity != null)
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
                              )
                            else
                              Image.network(
                                item['url'] ?? '',
                                fit: BoxFit.cover,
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
