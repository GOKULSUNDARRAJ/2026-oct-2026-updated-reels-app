const fs = require('fs');
const path = 'lib/edit_reel_screen.dart';
let content = fs.readFileSync(path, 'utf8');

// 1. Remove _openBottomEditorSheet method completely
const bottomSheetMethodStart = content.indexOf('  void _openBottomEditorSheet() {');
const bottomSheetMethodEnd = content.indexOf('  @override\n  Widget build(BuildContext context) {');
if (bottomSheetMethodStart !== -1 && bottomSheetMethodEnd !== -1) {
    content = content.substring(0, bottomSheetMethodStart) + content.substring(bottomSheetMethodEnd);
}

// 2. Wrap the video preview column in AnimatedBuilder
const columnStartMarker = '              child: Column(\n                crossAxisAlignment: CrossAxisAlignment.stretch,\n                children: [';
const columnStartIndex = content.indexOf(columnStartMarker);

if (columnStartIndex !== -1) {
    const animatedBuilderPrefix = `              child: AnimatedBuilder(
                animation: _slideController,
                builder: (context, child) {
                  final scale = 1.0 - (_slideController.value * 0.4);
                  return Transform.translate(
                    offset: Offset(0, _slideController.value * 20),
                    child: Transform.scale(
                      scale: scale,
                      alignment: Alignment.topCenter,
                      child: child,
                    ),
                  );
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [`;
    
    content = content.replace(columnStartMarker, animatedBuilderPrefix);
}

// 3. Re-inject the Timeline Editor Dummy UI at the bottom of the Stack
// We need to find the end of the Stack's children array.
// Look for the "Edit Video" button
const editVideoButton = `                            // OVERLAY: Bottom Tools & Edit Video Button
                            if (!_isTextEditingActive)
                              Positioned(
                                bottom: 20,
                                left: 0,
                                right: 0,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    GestureDetector(
                                      onTap: _openBottomEditorSheet,
                                      child: Container(`;
const editVideoButtonIndex = content.indexOf(editVideoButton);
if (editVideoButtonIndex !== -1) {
    // Replace `onTap: _openBottomEditorSheet,` with `onTap: () { _slideController.forward(); setState(() => _isTimelineMode = true); },`
    content = content.replace(
        'onTap: _openBottomEditorSheet,',
        'onTap: () {\n                                        _slideController.forward();\n                                        setState(() => _isTimelineMode = true);\n                                      },'
    );
}

// 4. Inject the dummy timeline editor sliding panel at the end of the Stack
const stackEndMarker = '                          ], // End of Top Nav Row';
// Wait, that's inside the Top Nav. We need to find the end of the main Stack children.
// Let's use a reliable marker. The Edit Video button Positioned ends with:
// '                                    ),'
// '                                  ],'
// '                                ),'
// '                              ),'
// '                          ],' // stack children end
const mainStackEndMarker = '                          ],\n                        ),\n                      ),\n                      // ================= END PREVIEW MODE =================\n';
const mainStackEndIndex = content.indexOf(mainStackEndMarker);

if (mainStackEndIndex !== -1) {
    const slidePanel = `
                            // Timeline Mode (Sliding panel)
                            Align(
                              alignment: Alignment.bottomCenter,
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: const Offset(0, 1),
                                  end: Offset.zero,
                                ).animate(CurvedAnimation(
                                  parent: _slideController,
                                  curve: Curves.easeOutCubic,
                                  reverseCurve: Curves.easeInCubic,
                                )),
                                child: Container(
                                  height: MediaQuery.of(context).size.height * 0.55,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF121212),
                                    border: Border(top: BorderSide(color: Colors.white24, width: 1)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      // Top Nav for Editor
                                      Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                        child: Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            GestureDetector(
                                              onTap: () {
                                                _slideController.reverse();
                                                setState(() => _isTimelineMode = false);
                                              },
                                              child: const Text('Cancel', style: TextStyle(color: Colors.white70, fontSize: 16)),
                                            ),
                                            const Text('Edit Video', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                                            GestureDetector(
                                              onTap: () {
                                                _slideController.reverse();
                                                setState(() => _isTimelineMode = false);
                                              },
                                              child: const Text('Done', style: TextStyle(color: Colors.blueAccent, fontSize: 16, fontWeight: FontWeight.bold)),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const Divider(color: Colors.white10, height: 1),
                                      // Dummy UI List
                                      Expanded(
                                        child: ListView(
                                          padding: const EdgeInsets.all(16),
                                          children: [
                                            _buildDummyOptionInline(Icons.cut, 'Trim Video'),
                                            _buildDummyOptionInline(Icons.music_note, 'Add Music'),
                                            _buildDummyOptionInline(Icons.text_fields, 'Add Text'),
                                            _buildDummyOptionInline(Icons.filter_b_and_w, 'Filters'),
                                            _buildDummyOptionInline(Icons.speed, 'Speed'),
                                            _buildDummyOptionInline(Icons.crop, 'Crop'),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
`;
    content = content.substring(0, mainStackEndIndex) + slidePanel + content.substring(mainStackEndIndex);
}

// 5. Inject the _buildDummyOptionInline method inside the class (near build)
const buildMethodIndex = content.indexOf('  @override\n  Widget build(BuildContext context) {');
if (buildMethodIndex !== -1) {
    const dummyMethod = `  Widget _buildDummyOptionInline(IconData icon, String title) {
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
  }\n\n`;
    content = content.substring(0, buildMethodIndex) + dummyMethod + content.substring(buildMethodIndex);
}

// Write file
fs.writeFileSync(path, content, 'utf8');
console.log('Successfully applied split screen layout refactor.');
