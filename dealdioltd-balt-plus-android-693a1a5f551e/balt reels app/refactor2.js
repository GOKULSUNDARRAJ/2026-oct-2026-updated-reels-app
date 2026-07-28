const fs = require('fs');
const path = 'lib/edit_reel_screen.dart';
const recoveredPath = 'lib/recovered.dart';

let content = fs.readFileSync(path, 'utf8');
let recovered = fs.readFileSync(recoveredPath, 'utf8');

// Find SlideTransition in recovered
const slideStart = recovered.indexOf('SlideTransition(');
const childStart = recovered.indexOf('child: GestureDetector(', slideStart);
// Wait, the GestureDetector handles vertical drags. We probably want the child of that.
// Let's just extract the Container(color: Colors.black, child: Column(...))
const containerStart = recovered.indexOf('child: Container(', childStart);

// Let's just find the start of the Column inside the Container
const columnStartMarker = '              // ================= STEPS 2 & 3: TIMELINE EDITOR MODE =================';
const columnStartIndex = recovered.indexOf(columnStartMarker, slideStart);

// We need the end of the timeline mode column.
// Let's find the end of the Row at the bottom of the Column.
const endRowMarker = '                          _buildToolButton(Icons.emoji_emotions_outlined, \'Stickers\', onTap: _openStickersDialog),\n                        ],\n                      );\n                    }\n                  },\n                ),\n              ),';
const columnEndIndex = recovered.indexOf(endRowMarker, columnStartIndex);

if (columnStartIndex !== -1 && columnEndIndex !== -1) {
    let timelineCode = recovered.substring(columnStartIndex, columnEndIndex + endRowMarker.length);
    
    // Create the bottom sheet method
    const bottomSheetMethod = `
  void _openBottomEditorSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            // Need a reference to setModalState if we want to update the bottom sheet UI locally,
            // but the main setState works since showModalBottomSheet is in the same state class, 
            // EXCEPT for some local dialog updates. We will just use DraggableScrollableSheet for drag-to-close.
            return DraggableScrollableSheet(
              initialChildSize: 0.8,
              minChildSize: 0.3,
              maxChildSize: 0.95,
              builder: (context, scrollController) {
                return Container(
                  decoration: const BoxDecoration(
                    color: Color(0xFF1C1C1E),
                    borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Drag indicator
                      Center(
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 12),
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.white24,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      
                      // Rest of the timeline wrapped in Expanded so it can scroll
                      Expanded(
                        child: SingleChildScrollView(
                          controller: scrollController,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
` + timelineCode + `
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    ).then((_) {
      setState(() {
        _isTimelineMode = false;
      });
    });
    
    setState(() {
      _isTimelineMode = true;
    });
  }
`;

    // Inject this before `Widget build(BuildContext context)`
    const buildMarker = '  @override\n  Widget build(BuildContext context) {';
    const buildIndex = content.indexOf(buildMarker);
    if (buildIndex !== -1) {
        content = content.substring(0, buildIndex) + bottomSheetMethod + '\n' + content.substring(buildIndex);
    }
    
    // Now replace the Swipe Up button with Edit Video button
    const oldSwipe = `                            // OVERLAY: Bottom Tools & Swipe Up
                            if (!_isTextEditingActive)
                              Positioned(
                                bottom: 20,
                                left: 0,
                                right: 0,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    GestureDetector(
                                      onTap: () {
                                        _slideController.forward();
                                        setState(() => _isTimelineMode = true);
                                      },
                                      child: const Column(
                                        children: [
                                          Icon(Icons.keyboard_arrow_up_rounded, color: Colors.white70, size: 28),
                                          Text(
                                            'Swipe up to edit',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              shadows: [Shadow(color: Colors.black45, blurRadius: 2, offset: Offset(0, 1))],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),`;

    const newSwipe = `                            // OVERLAY: Bottom Tools & Edit Video Button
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
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withOpacity(0.55),
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.edit_rounded, color: Colors.white, size: 18),
                                            SizedBox(width: 8),
                                            Text(
                                              'Edit Video',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),`;

    content = content.replace(oldSwipe, newSwipe);
    
    fs.writeFileSync(path, content, 'utf8');
    console.log('Successfully injected _openBottomEditorSheet and updated button.');
} else {
    console.log('Failed to extract timeline code.');
}
