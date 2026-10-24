const fs = require('fs');
const path = 'lib/edit_reel_screen.dart';

let content = fs.readFileSync(path, 'utf8');

const bottomSheetMethod = `
  void _openBottomEditorSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(0.5),
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.5,
          minChildSize: 0.3,
          maxChildSize: 0.9,
          builder: (context, scrollController) {
            return Container(
              decoration: const BoxDecoration(
                color: Color(0xFF1C1C1E),
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Column(
                children: [
                  // Drag Handle
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(top: 12, bottom: 8),
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  // Top Navigation Bar
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        GestureDetector(
                          onTap: () {
                            Navigator.pop(context);
                          },
                          child: const Text('Cancel', style: TextStyle(color: Colors.white70, fontSize: 16)),
                        ),
                        const Text('Edit Video', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                        GestureDetector(
                          onTap: () {
                            Navigator.pop(context);
                          },
                          child: const Text('Done', style: TextStyle(color: Colors.blueAccent, fontSize: 16, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ),
                  const Divider(color: Colors.white10, height: 1),
                  // Editing Options (Dummy UI as requested)
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.all(16),
                      children: [
                        _buildDummyOption(Icons.cut, 'Trim Video'),
                        _buildDummyOption(Icons.music_note, 'Add Music'),
                        _buildDummyOption(Icons.text_fields, 'Add Text'),
                        _buildDummyOption(Icons.filter_b_and_w, 'Filters'),
                        _buildDummyOption(Icons.speed, 'Speed'),
                        _buildDummyOption(Icons.crop, 'Crop'),
                      ],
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

  Widget _buildDummyOption(IconData icon, String title) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.white, size: 24),
          const SizedBox(width: 16),
          Text(title, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500)),
          const Spacer(),
          const Icon(Icons.chevron_right, color: Colors.white54, size: 20),
        ],
      ),
    );
  }
`;

// Inject this before Widget build(BuildContext context)
const buildIndex = content.indexOf('  @override\\n  Widget build(BuildContext context) {');
if (buildIndex !== -1) {
    content = content.substring(0, buildIndex) + bottomSheetMethod + '\\n' + content.substring(buildIndex);
}

// Now replace the Swipe Up button with Edit Video button
const oldSwipe = '                            // OVERLAY: Bottom Tools & Swipe Up\\n' +
'                            if (!_isTextEditingActive)\\n' +
'                              Positioned(\\n' +
'                                bottom: 20,\\n' +
'                                left: 0,\\n' +
'                                right: 0,\\n' +
'                                child: Column(\\n' +
'                                  mainAxisSize: MainAxisSize.min,\\n' +
'                                  children: [\\n' +
'                                    GestureDetector(\\n' +
'                                      onTap: () {\\n' +
'                                        _slideController.forward();\\n' +
'                                        setState(() => _isTimelineMode = true);\\n' +
'                                      },\\n' +
'                                      child: const Column(\\n' +
'                                        children: [\\n' +
'                                          Icon(Icons.keyboard_arrow_up_rounded, color: Colors.white70, size: 28),\\n' +
'                                          Text(\\n' +
'                                            \\'Swipe up to edit\\',\\n' +
'                                            style: TextStyle(\\n' +
'                                              color: Colors.white,\\n' +
'                                              fontSize: 13,\\n' +
'                                              fontWeight: FontWeight.w600,\\n' +
'                                              shadows: [Shadow(color: Colors.black45, blurRadius: 2, offset: Offset(0, 1))],\\n' +
'                                            ),\\n' +
'                                          ),\\n' +
'                                        ],\\n' +
'                                      ),\\n' +
'                                    ),';

const newSwipe = '                            // OVERLAY: Bottom Tools & Edit Video Button\\n' +
'                            if (!_isTextEditingActive)\\n' +
'                              Positioned(\\n' +
'                                bottom: 20,\\n' +
'                                left: 0,\\n' +
'                                right: 0,\\n' +
'                                child: Column(\\n' +
'                                  mainAxisSize: MainAxisSize.min,\\n' +
'                                  children: [\\n' +
'                                    GestureDetector(\\n' +
'                                      onTap: _openBottomEditorSheet,\\n' +
'                                      child: Container(\\n' +
'                                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),\\n' +
'                                        decoration: BoxDecoration(\\n' +
'                                          color: Colors.black.withOpacity(0.6),\\n' +
'                                          borderRadius: BorderRadius.circular(20),\\n' +
'                                          border: Border.all(color: Colors.white24, width: 1),\\n' +
'                                        ),\\n' +
'                                        child: const Row(\\n' +
'                                          mainAxisSize: MainAxisSize.min,\\n' +
'                                          children: [\\n' +
'                                            Icon(Icons.edit_rounded, color: Colors.white, size: 18),\\n' +
'                                            SizedBox(width: 8),\\n' +
'                                            Text(\\n' +
'                                              \\'Edit Video\\',\\n' +
'                                              style: TextStyle(\\n' +
'                                                color: Colors.white,\\n' +
'                                                fontSize: 14,\\n' +
'                                                fontWeight: FontWeight.w600,\\n' +
'                                              ),\\n' +
'                                            ),\\n' +
'                                          ],\\n' +
'                                        ),\\n' +
'                                      ),\\n' +
'                                    ),';

content = content.replace(oldSwipe, newSwipe);

fs.writeFileSync(path, content, 'utf8');
console.log('Successfully injected _openBottomEditorSheet and updated button.');
