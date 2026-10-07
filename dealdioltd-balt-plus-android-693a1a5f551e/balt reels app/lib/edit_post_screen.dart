import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'publish_reel_screen.dart';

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
  String? _selectedFilterName;
  ColorFilter? _activeColorFilter;
  bool _isFitMode = false;
  
  // Audio state
  String? _audioTitle;
  String? _audioUrl;
  AudioPlayer? _audioPlayer;
  bool _isPlayingAudio = false;

  // Text overlay state
  List<Map<String, dynamic>> _textOverlays = [];
  bool _isEditingText = false;
  final TextEditingController _textController = TextEditingController();
  Color _selectedTextColor = Colors.white;

  final List<Map<String, dynamic>> _filters = [
    {'name': 'Normal', 'filter': null},
    {'name': 'Clarendon', 'filter': const ColorFilter.mode(Color(0x33007AFF), BlendMode.colorBurn)},
    {'name': 'Gingham', 'filter': const ColorFilter.mode(Color(0x22E6E6FA), BlendMode.softLight)},
    {'name': 'Moon', 'filter': const ColorFilter.mode(Color(0xFF808080), BlendMode.saturation)},
    {'name': 'Lark', 'filter': const ColorFilter.mode(Color(0x22FFD700), BlendMode.colorDodge)},
    {'name': 'Reyes', 'filter': const ColorFilter.mode(Color(0x33FFDAB9), BlendMode.softLight)},
    {'name': 'Juno', 'filter': const ColorFilter.mode(Color(0x33FF4500), BlendMode.overlay)},
    {'name': 'Slumber', 'filter': const ColorFilter.mode(Color(0x448B4513), BlendMode.softLight)},
    {'name': 'Crema', 'filter': const ColorFilter.mode(Color(0x22FFF8DC), BlendMode.multiply)},
    {'name': 'Ludwig', 'filter': const ColorFilter.mode(Color(0x22FF8C00), BlendMode.overlay)},
    {'name': 'Aden', 'filter': const ColorFilter.mode(Color(0x33D8BFD8), BlendMode.color)},
    {'name': 'Perpetua', 'filter': const ColorFilter.mode(Color(0x3300FA9A), BlendMode.softLight)},
    {'name': 'Sepia', 'filter': const ColorFilter.mode(Color(0xAA704214), BlendMode.color)},
    {'name': 'B&W', 'filter': const ColorFilter.mode(Color(0xFF000000), BlendMode.saturation)},
  ];

  @override
  void dispose() {
    _audioPlayer?.stop();
    _audioPlayer?.dispose();
    _textController.dispose();
    super.dispose();
  }

  void _openFiltersDialog() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Container(
              height: 200,
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      'Photo Filters',
                      style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: _filters.length,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemBuilder: (context, index) {
                        final filter = _filters[index];
                        final isSelected = _selectedFilterName == filter['name'] ||
                            (_selectedFilterName == null && filter['name'] == 'Normal');
                        return GestureDetector(
                          onTap: () {
                            setState(() {
                              _selectedFilterName = filter['name'];
                              _activeColorFilter = filter['filter'] as ColorFilter?;
                            });
                            setSheetState(() {});
                          },
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 6),
                            child: Column(
                              children: [
                                Container(
                                  width: 70,
                                  height: 70,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isSelected ? const Color(0xFF007AFF) : Colors.transparent,
                                      width: 2.5,
                                    ),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: ColorFiltered(
                                      colorFilter: (filter['filter'] as ColorFilter?) ??
                                          const ColorFilter.mode(Colors.transparent, BlendMode.dst),
                                      child: widget.mediaPath != null
                                          ? Image.file(File(widget.mediaPath!), fit: BoxFit.cover)
                                          : (widget.thumbnailBytes != null
                                              ? Image.memory(widget.thumbnailBytes!, fit: BoxFit.cover)
                                              : Image.network(widget.mockUrl ?? '', fit: BoxFit.cover)),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  filter['name'],
                                  style: TextStyle(
                                    color: isSelected ? const Color(0xFF007AFF) : Colors.white70,
                                    fontSize: 12,
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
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

  void _openAudioDialog() {
    final TextEditingController searchController = TextEditingController();
    final List<Map<String, String>> sampleTracks = [
      {'title': 'Alaak - Rokesh', 'url': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3'},
      {'title': 'Chill Vibes - Summer Beat', 'url': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-2.mp3'},
      {'title': 'Acoustic Morning - Balt Original', 'url': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-3.mp3'},
      {'title': 'Lo-Fi Sunset - Chill', 'url': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-4.mp3'},
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.55,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Add Music to Post', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: searchController,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Search music...',
                  hintStyle: const TextStyle(color: Colors.grey),
                  prefixIcon: const Icon(Icons.search, color: Colors.grey),
                  filled: true,
                  fillColor: const Color(0xFF2C2C2E),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: ListView.builder(
                  itemCount: sampleTracks.length,
                  itemBuilder: (context, index) {
                    final track = sampleTracks[index];
                    final isCurrent = _audioTitle == track['title'];
                    return ListTile(
                      leading: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xFF007AFF).withOpacity(0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(isCurrent ? Icons.music_note : Icons.play_arrow_rounded, color: const Color(0xFF007AFF)),
                      ),
                      title: Text(track['title']!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      subtitle: const Text('Original Audio', style: TextStyle(color: Colors.grey, fontSize: 12)),
                      trailing: isCurrent
                          ? const Icon(Icons.check_circle, color: Color(0xFF007AFF))
                          : const Icon(Icons.add, color: Colors.white),
                      onTap: () async {
                        setState(() {
                          _audioTitle = track['title'];
                          _audioUrl = track['url'];
                        });
                        Navigator.pop(context);
                        _playAudioPreview(track['url']!);
                      },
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

  void _playAudioPreview(String url) async {
    try {
      _audioPlayer?.stop();
      _audioPlayer = AudioPlayer();
      await _audioPlayer!.play(UrlSource(url));
      setState(() => _isPlayingAudio = true);
    } catch (e) {
      debugPrint("Audio preview error: $e");
    }
  }

  void _addTextOverlay() {
    if (_textController.text.trim().isEmpty) return;
    setState(() {
      _textOverlays.add({
        'text': _textController.text.trim(),
        'color': _selectedTextColor,
        'position': const Offset(120, 300),
      });
      _textController.clear();
      _isEditingText = false;
    });
  }

  void _finishEditingPost() {
    final imagePath = widget.mediaPath ?? widget.mockUrl ?? '';
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => PublishReelScreen(
          mediaPath: imagePath,
          isVideo: false,
          audioUrl: _audioUrl,
          audioTitle: _audioTitle,
          filterName: _selectedFilterName,
        ),
      ),
    );
  }

  Widget _buildToolButton(IconData icon, String label, {VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.5),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w500)),
        ],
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
            // ── Photo Preview Canvas ──
            Positioned.fill(
              child: ClipRRect(
                child: ColorFiltered(
                  colorFilter: _activeColorFilter ?? const ColorFilter.mode(Colors.transparent, BlendMode.dst),
                  child: InteractiveViewer(
                    minScale: 0.8,
                    maxScale: 3.0,
                    child: Center(
                      child: widget.mediaPath != null
                          ? Image.file(
                              File(widget.mediaPath!),
                              fit: _isFitMode ? BoxFit.contain : BoxFit.cover,
                              width: double.infinity,
                              height: double.infinity,
                            )
                          : (widget.thumbnailBytes != null
                              ? Image.memory(
                                  widget.thumbnailBytes!,
                                  fit: _isFitMode ? BoxFit.contain : BoxFit.cover,
                                  width: double.infinity,
                                  height: double.infinity,
                                )
                              : Image.network(
                                  widget.mockUrl ?? '',
                                  fit: _isFitMode ? BoxFit.contain : BoxFit.cover,
                                  width: double.infinity,
                                  height: double.infinity,
                                )),
                    ),
                  ),
                ),
              ),
            ),

            // ── Render Text Overlays ──
            ..._textOverlays.map((item) {
              return Positioned(
                left: (item['position'] as Offset).dx,
                top: (item['position'] as Offset).dy,
                child: GestureDetector(
                  onPanUpdate: (details) {
                    setState(() {
                      item['position'] = (item['position'] as Offset) + details.delta;
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      item['text'],
                      style: TextStyle(
                        color: item['color'] as Color,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              );
            }),

            // ── Top Bar: Back & Music Selector ──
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

            // ── Instagram Action Bar (Above bottom bar) ──
            Positioned(
              bottom: 80,
              left: 0,
              right: 0,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildToolButton(Icons.music_note_rounded, 'Audio', onTap: _openAudioDialog),
                    const SizedBox(width: 28),
                    _buildToolButton(Icons.text_fields_rounded, 'Text', onTap: () => setState(() => _isEditingText = true)),
                    const SizedBox(width: 28),
                    _buildToolButton(Icons.color_lens_outlined, 'Filter', onTap: _openFiltersDialog),
                    const SizedBox(width: 28),
                    _buildToolButton(Icons.crop_rotate_rounded, 'Fit', onTap: () => setState(() => _isFitMode = !_isFitMode)),
                  ],
                ),
              ),
            ),

            // ── Bottom Navigation Bar: Edit photo & Next ──
            Positioned(
              bottom: 16,
              left: 16,
              right: 16,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  GestureDetector(
                    onTap: _openFiltersDialog,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1C1C1E),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: const Text(
                        'Edit photo',
                        style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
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
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Next',
                            style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                          ),
                          SizedBox(width: 6),
                          Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 16),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Text Input Overlay Modal ──
            if (_isEditingText)
              Container(
                color: Colors.black87,
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Theme(
                      data: Theme.of(context).copyWith(
                        textSelectionTheme: const TextSelectionThemeData(
                          cursorColor: Color(0xFF5CC8BD),
                          selectionColor: Color(0x665CC8BD),
                          selectionHandleColor: Color(0xFF5CC8BD),
                        ),
                      ),
                      child: TextField(
                        controller: _textController,
                        autofocus: true,
                        cursorColor: const Color(0xFF5CC8BD),
                        style: TextStyle(color: _selectedTextColor, fontSize: 28, fontWeight: FontWeight.bold),
                        textAlign: TextAlign.center,
                        decoration: const InputDecoration(
                          hintText: 'Type text...',
                          hintStyle: TextStyle(color: Colors.grey),
                          border: InputBorder.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF007AFF),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      ),
                      onPressed: _addTextOverlay,
                      child: const Text('Done', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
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
