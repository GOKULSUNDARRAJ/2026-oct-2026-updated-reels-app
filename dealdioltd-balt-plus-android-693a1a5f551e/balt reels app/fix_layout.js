const fs = require('fs');
const path = 'lib/edit_reel_screen.dart';

let content = fs.readFileSync(path, 'utf8');

// 1. Remove SafeArea around the main Stack
content = content.replace(
  '        body: SafeArea(\n          child: Stack(',
  '        body: Stack('
);

// 2. Remove the closing brace of SafeArea
content = content.replace(
  '      child: Stack(\n        children: [\n          childWidget,\n          if (_isTextEditingActive) _buildTextEditingOverlay(),\n        ],\n      ),\n    ),\n  );\n  }',
  '      child: Stack(\n        children: [\n          childWidget,\n          if (_isTextEditingActive) _buildTextEditingOverlay(),\n        ],\n      ),\n  );\n  }'
);

// 3. Remove the Column, Expanded, and ClipRRect
const oldLayoutStart = `                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
              // ================= STEP 1: PREVIEW / LANDING MODE =================
              // 1. Top Navigation Bar is now overlaid inside the Stack below.

              // 2. Video Preview Screen (Landing screen style)
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                        child: Container(
                          color: const Color(0xFF1C1C1E),
                          child: GestureDetector(`;
const newLayoutStart = `                child: GestureDetector(`;

content = content.replace(oldLayoutStart, newLayoutStart);

// 4. We need to fix the bottom part of that Column.
const oldLayoutEnd = `                          ],
                        ),
                      ),
                    ),
                  ),
          ),

              // 4. Bottom action panel (Edit video / Next)
              if (!_isTextEditingActive)
                Container(
                  color: Colors.black,
                  padding: const EdgeInsets.only(left: 20, right: 20, bottom: 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Edit video button
                      GestureDetector(
                        onTap: () {
                          _slideController.forward();
                          setState(() => _isTimelineMode = true);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: const Text(
                            'Edit video',
                            style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),

                      // Next button
                      GestureDetector(
                        onTap: _finishEditing,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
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
                              Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 14),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                ],
              ),`;

const newLayoutEnd = `                            // Next button floating at bottom right
                            if (!_isTextEditingActive)
                              Positioned(
                                bottom: 120, // above the tool bar
                                right: 16,
                                child: SafeArea(
                                  child: GestureDetector(
                                    onTap: _finishEditing,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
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
                                          Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 14),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
`;

content = content.replace(oldLayoutEnd, newLayoutEnd);

// Also need to push the tools overlay up a bit, it was bottom: 20
content = content.replace(
  '                                bottom: 20,\n                                left: 0,\n                                right: 0,\n                                child: Column(',
  '                                bottom: 40,\n                                left: 0,\n                                right: 0,\n                                child: SafeArea(child: Column('
);
// wait, the closing of the SafeArea for the tools overlay
content = content.replace(
  '                                        _buildToolButton(Icons.emoji_emotions_outlined, \'Stickers\', onTap: _openStickersDialog),\n                                      ],\n                                    ),\n                                  ],\n                                ),\n                              ),',
  '                                        _buildToolButton(Icons.emoji_emotions_outlined, \'Stickers\', onTap: _openStickersDialog),\n                                      ],\n                                    ),\n                                  ],\n                                ),\n                              )),'
);

fs.writeFileSync(path, content, 'utf8');
console.log('Layout fixed!');
