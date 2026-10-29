part of 'ai_chat_editor_screen.dart';

extension _AIChatEditorToolsPart on _AIChatEditorScreenState {
  Widget _buildSuggestionChip(String label, String command) {
    return ActionChip(
      backgroundColor: const Color(0xFF2C2C2E),
      label: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
      onPressed: () => _sendMessage(command),
    );
  }

  Widget _buildColorPickerWidget() {
    final activeText = _texts.isNotEmpty ? _texts.last : null;
    if (activeText == null) return const SizedBox.shrink();

    Color currentColor = HSVColor.fromAHSV(1.0, _hue, _saturation, _brightness).toColor();

    final List<Color> presets = [
      Colors.white,
      Colors.black,
      Colors.red,
      Colors.orange,
      Colors.yellow,
      Colors.green,
      Colors.blue,
      Colors.purple,
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10, width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Customize Text Color',
            style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Icon(Icons.colorize_rounded, color: Colors.white54, size: 20),
              ...presets.map((color) {
                final isSelected = currentColor.value == color.value;
                return GestureDetector(
                  onTap: () {
                    final hsv = HSVColor.fromColor(color);
                    setState(() {
                      _hue = hsv.hue;
                      _saturation = hsv.saturation;
                      _brightness = hsv.value;
                      activeText.color = color;
                    });
                  },
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSelected ? Colors.white : Colors.transparent,
                        width: 2.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.3),
                          blurRadius: 2,
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ],
          ),
          const SizedBox(height: 16),
          _buildColorSliderRow('H', _hue, 0.0, 360.0, (val) {
            setState(() {
              _hue = val;
              activeText.color = HSVColor.fromAHSV(1.0, _hue, _saturation, _brightness).toColor();
            });
          }, LinearGradient(
            colors: List.generate(360, (index) => HSVColor.fromAHSV(1.0, index.toDouble(), 1.0, 1.0).toColor()),
          )),
          const SizedBox(height: 12),
          _buildColorSliderRow('S', _saturation, 0.0, 1.0, (val) {
            setState(() {
              _saturation = val;
              activeText.color = HSVColor.fromAHSV(1.0, _hue, _saturation, _brightness).toColor();
            });
          }, LinearGradient(
            colors: [
              HSVColor.fromAHSV(1.0, _hue, 0.0, _brightness).toColor(),
              HSVColor.fromAHSV(1.0, _hue, 1.0, _brightness).toColor(),
            ],
          )),
          const SizedBox(height: 12),
          _buildColorSliderRow('B', _brightness, 0.0, 1.0, (val) {
            setState(() {
              _brightness = val;
              activeText.color = HSVColor.fromAHSV(1.0, _hue, _saturation, _brightness).toColor();
            });
          }, LinearGradient(
            colors: [
              Colors.black,
              HSVColor.fromAHSV(1.0, _hue, _saturation, 1.0).toColor(),
            ],
          )),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => _sendMessage('done color'),
              child: const Text('Apply Color ✅', style: TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold, fontSize: 12)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildColorSliderRow(String label, double value, double min, double max, ValueChanged<double> onChanged, Gradient trackGradient) {
    return Row(
      children: [
        SizedBox(
          width: 16,
          child: Text(
            label,
            style: const TextStyle(color: Colors.white54, fontSize: 11, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            height: 12,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              gradient: trackGradient,
            ),
            child: SliderTheme(
              data: SliderThemeData(
                trackHeight: 12,
                activeTrackColor: Colors.transparent,
                inactiveTrackColor: Colors.transparent,
                thumbColor: Colors.white,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: Slider(
                value: value,
                min: min,
                max: max,
                onChanged: onChanged,
              ),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildSuggestionChipsList() {
    if (_waitingForMusicTrimLength) {
      return [
        _buildSuggestionChip('5 Seconds ⏱️', '5'),
        const SizedBox(width: 8),
        _buildSuggestionChip('10 Seconds ⏱️', '10'),
        const SizedBox(width: 8),
        _buildSuggestionChip('15 Seconds ⏱️', '15'),
      ];
    }

    if (_waitingForMusicTrimChoice) {
      return [
        _buildSuggestionChip('Trim Audio ✂️', 'trim music'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Keep Full Song ⏭️', 'keep full song'),
      ];
    }

    if (_waitingForMusicVideoStartChoice) {
      return [
        _buildSuggestionChip('Start at 0s ⏱️', '0'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Start at 2s ⏱️', '2'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Start at 5s ⏱️', '5'),
      ];
    }

    if (_waitingForStickerDurationType) {
      return [
        _buildSuggestionChip('Total Duration ⏳', 'total duration'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Start & End Times 🕒', 'start end times'),
      ];
    }

    if (_waitingForStickerStartTime) {
      return [
        _buildSuggestionChip('Start at 0s ⏱️', '0'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Start at 2s ⏱️', '2'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Start at 5s ⏱️', '5'),
      ];
    }

    if (_waitingForStickerEndTime) {
      final defaultEnd = (_tempStickerStartTime ?? 0.0) + 5.0;
      return [
        _buildSuggestionChip('Show for 3s (End: ${(_tempStickerStartTime ?? 0.0) + 3}s) ⏱️', '${(_tempStickerStartTime ?? 0.0) + 3}'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Show for 5s (End: ${defaultEnd}s) ⏱️', '$defaultEnd'),
      ];
    }

    if (_waitingForTextActionChoice) {
      return [
        _buildSuggestionChip('Write New ✍️', 'write new'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Edit Existing ✏️', 'edit existing'),
      ];
    }

    if (_waitingForTextChoice) {
      if (_texts.isEmpty) return [];
      return [
        ...List.generate(_texts.length, (idx) => [
          _buildSuggestionChip('Text ${idx + 1}: "${_texts[idx].text}" ✏️', 'text ${idx + 1}'),
          const SizedBox(width: 8),
        ]).expand((x) => x).toList()..removeLast()
      ];
    }

    if (_waitingForAlignmentItemChoice) {
      final List<Widget> chips = [];
      for (int i = 0; i < _texts.length; i++) {
        chips.add(_buildSuggestionChip('Text ${i + 1}: "${_texts[i].text}" 💬', 'text ${i + 1}'));
        chips.add(const SizedBox(width: 8));
      }
      for (int i = 0; i < _stickers.length; i++) {
        chips.add(_buildSuggestionChip('Sticker ${i + 1}: ${_stickers[i]} 🤤', 'sticker ${i + 1}'));
        chips.add(const SizedBox(width: 8));
      }
      if (chips.isNotEmpty) {
        chips.removeLast();
      }
      return chips;
    }

    if (_waitingForSizeItemChoice) {
      final List<Widget> chips = [];
      for (int i = 0; i < _texts.length; i++) {
        chips.add(_buildSuggestionChip('Text ${i + 1}: "${_texts[i].text}" 💬', 'text ${i + 1}'));
        chips.add(const SizedBox(width: 8));
      }
      for (int i = 0; i < _stickers.length; i++) {
        chips.add(_buildSuggestionChip('Sticker ${i + 1}: ${_stickers[i]} 🤤', 'sticker ${i + 1}'));
        chips.add(const SizedBox(width: 8));
      }
      if (chips.isNotEmpty) {
        chips.removeLast();
      }
      return chips;
    }

    if (_waitingForTrimStartTime) {
      return [
        _buildSuggestionChip('Start at 0s ⏱️', '0'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Start at 2s ⏱️', '2'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Start at 5s ⏱️', '5'),
      ];
    }

    if (_waitingForTrimEndTime) {
      final double startVal = _tempTrimStartTime ?? 0.0;
      return [
        _buildSuggestionChip('End at ${startVal + 3}s (3s Trim) ⏱️', '${startVal + 3}'),
        const SizedBox(width: 8),
        _buildSuggestionChip('End at ${startVal + 5}s (5s Trim) ⏱️', '${startVal + 5}'),
        const SizedBox(width: 8),
        _buildSuggestionChip('End at ${startVal + 10}s (10s Trim) ⏱️', '${startVal + 10}'),
      ];
    }

    if (_waitingForTextDurationType) {
      return [
        _buildSuggestionChip('Total Duration ⏳', 'total duration'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Start & End Times 🕒', 'start end times'),
      ];
    }

    if (_waitingForTextDurationNumber) {
      return [
        _buildSuggestionChip('3 Seconds ⏱️', '3'),
        const SizedBox(width: 8),
        _buildSuggestionChip('5 Seconds ⏱️', '5'),
        const SizedBox(width: 8),
        _buildSuggestionChip('10 Seconds ⏱️', '10'),
      ];
    }

    if (_tempTextDurationValue != null) {
      return [
        _buildSuggestionChip('Seconds ⏱️', 'duration seconds'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Minutes ⏳', 'duration minutes'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Hours ⏰', 'duration hours'),
      ];
    }

    if (_waitingForTextStartTime) {
      return [
        _buildSuggestionChip('Start at 0s ⏱️', '0'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Start at 2s ⏱️', '2'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Start at 5s ⏱️', '5'),
      ];
    }

    if (_waitingForTextEndTime) {
      final defaultEnd = (_tempTextStartTime ?? 0.0) + 5.0;
      return [
        _buildSuggestionChip('Show for 3s (End: ${(_tempTextStartTime ?? 0.0) + 3}s) ⏱️', '${(_tempTextStartTime ?? 0.0) + 3}'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Show for 5s (End: ${defaultEnd}s) ⏱️', '$defaultEnd'),
      ];
    }

    if (_pendingTrimNumber != null) {
      return [
        _buildSuggestionChip('${_pendingTrimNumber} Seconds ⏱️', '${_pendingTrimNumber} seconds'),
        const SizedBox(width: 8),
        _buildSuggestionChip('${_pendingTrimNumber} Minutes ⏳', '${_pendingTrimNumber} minutes'),
        const SizedBox(width: 8),
        _buildSuggestionChip('${_pendingTrimNumber} Hours ⏰', '${_pendingTrimNumber} hours'),
      ];
    }

    if (_waitingForStyleChoice) {
      final lastMsg = _messages.isNotEmpty ? _messages.last['text'] ?? '' : '';
      if (lastMsg.contains('animation')) {
        return [
          _buildSuggestionChip('Fade 🌫️', 'fade'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Scale 🔎', 'scale'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Typewriter ⌨️', 'typewriter'),
          const SizedBox(width: 8),
          _buildSuggestionChip('None ❌', 'none'),
        ];
      } else if (lastMsg.contains('font family')) {
        return [
          _buildSuggestionChip('Roboto 📱', 'roboto'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Classic 🏛️', 'classic'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Bold 🔤', 'bold'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Handwritten ✍️', 'handwritten'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Modern 📱', 'modern'),
        ];
      } else if (lastMsg.contains('background')) {
        return [
          _buildSuggestionChip('Enable Bg 🔳', 'enable bg'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Disable Bg ❌', 'disable bg'),
        ];
      } else if (lastMsg.contains('alignment')) {
        return [
          _buildSuggestionChip('Left ⬅️', 'left'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Center ⏺️', 'center'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Right ➡️', 'right'),
        ];
      } else {
        return [
          _buildSuggestionChip('Color 🎨', 'color'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Duration/Timing ⏱️', 'duration'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Animation 🎬', 'animation'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Font 🔤', 'font'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Background 🔳', 'background'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Alignment ↕️', 'alignment'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Size 📏', 'size'),
          const SizedBox(width: 8),
          _buildSuggestionChip('Done ✅', 'done'),
        ];
      }
    }

    if (_waitingForTrimClipChoice || _waitingForFilterClipChoice) {
      if (_clips.isEmpty) return [];
      return List.generate(_clips.length, (idx) => [
        _buildSuggestionChip('Clip ${idx + 1} 🎬', 'clip ${idx + 1}'),
        const SizedBox(width: 8),
      ]).expand((x) => x).toList()..removeLast();
    }

    if (_waitingForInsertLocation) {
      return [
        _buildSuggestionChip('Start of Video 🟥', 'start'),
        const SizedBox(width: 8),
        _buildSuggestionChip('End of Video 🟦', 'end'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Middle / Custom Time 🟧', 'middle'),
      ];
    }

    if (_waitingForCustomTime) {
      return [
        _buildSuggestionChip('2 Seconds ⏱️', '2'),
        const SizedBox(width: 8),
        _buildSuggestionChip('5 Seconds ⏱️', '5'),
        const SizedBox(width: 8),
        _buildSuggestionChip('10 Seconds ⏱️', '10'),
      ];
    }

    if (_pendingInsertIndex != null) {
      return [
        _buildSuggestionChip('Video 🎥', 'video'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Picture 📷', 'picture'),
      ];
    }

    if (_filterSelectedConfirmation) {
      return [
        _buildSuggestionChip('Done ✅', 'done'),
        const SizedBox(width: 8),
        _buildSuggestionChip('Change Filter 🔄', 'change'),
      ];
    }

    if (_showingFilterOptions) {
      return [
        ..._filterDefinitions.entries.expand((entry) => [
          _buildSuggestionChip(entry.value['name'] as String, 'apply ${entry.key} filter'),
          const SizedBox(width: 8),
        ]),
        _buildSuggestionChip('Back 🔙', 'back'),
      ];
    }

    return [
      _buildSuggestionChip('Trim ✂️', 'trim'),
      const SizedBox(width: 8),
      _buildSuggestionChip('AI Filters 🪄', 'filters'),
      const SizedBox(width: 8),
      _buildSuggestionChip('Add Clip ➕', 'add clip'),
      const SizedBox(width: 8),
      _buildSuggestionChip('Write Text ✍️', 'write'),
      const SizedBox(width: 8),
      _buildSuggestionChip('Make Bold 🔤', 'change font to Bold'),
      const SizedBox(width: 8),
      _buildSuggestionChip('Add Bg 🔳', 'enable text background'),
      const SizedBox(width: 8),
      _buildSuggestionChip('Add sticker 🤤', 'add sticker 🤤'),
      const SizedBox(width: 8),
      _buildSuggestionChip('Alignment 🎯', 'alignment'),
      const SizedBox(width: 8),
      _buildSuggestionChip('Size 📏', 'size'),
      const SizedBox(width: 8),
      _buildSuggestionChip('Music 🎵', 'music'),
      const SizedBox(width: 8),
      _buildSuggestionChip('Reset edits 🔄', 'reset edits'),
      const SizedBox(width: 8),
      _buildSuggestionChip('Clear chat 🗑️', 'clear chat'),
    ];
  }

  Map<String, String> _parseStickerText(String text) {
    String topHeader = "SPECIAL OFFER";
    String mainText = text;
    String footer = "LIMITED TIME OFFER";

    final upper = text.toUpperCase();

    if (upper.startsWith("BUY ") && upper.contains(" GET ") && upper.endsWith(" FREE")) {
      topHeader = upper.substring(0, upper.lastIndexOf(" FREE"));
      mainText = "FREE";
    } else if (upper.startsWith("BUY ")) {
      topHeader = "BUY & SAVE";
      mainText = upper;
    } else if (upper.contains("MEAL DEAL") || upper.contains("COMBO") || upper.contains("FEAST") || upper.contains("PACK") || upper.contains("BUCKET") || upper.contains("COMBO")) {
      topHeader = "COMBO DEAL";
      mainText = upper;
    } else if (upper.contains("OFF")) {
      topHeader = "DISCOUNT";
      mainText = upper;
    } else if (upper.contains("HAPPY HOUR")) {
      topHeader = "HAPPY HOUR";
      mainText = upper;
    } else if (upper.contains("LATE NIGHT")) {
      topHeader = "LATE NIGHT";
      mainText = upper;
    } else if (upper.contains("£") || upper.contains("\$") || upper.contains("FOR £") || upper.contains("FOR \$") || upper.contains("FROM ")) {
      topHeader = "BEST PRICE";
      mainText = upper;
    } else if (upper.startsWith("FREE ")) {
      topHeader = "FREE OFFER";
      mainText = upper.substring(5);
    }

    return {
      'header': topHeader,
      'main': mainText,
      'footer': footer,
    };
  }

  Widget _buildPhysicalSticker(String stickerText) {
    final parts = _parseStickerText(stickerText);
    final topHeader = parts['header']!;
    final mainText = parts['main']!;
    final footer = parts['footer']!;

    return Container(
      padding: const EdgeInsets.all(4.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.35),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFFFC72C),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFDAA520), width: 1.5),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFD12920),
                borderRadius: BorderRadius.circular(4),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.15),
                    blurRadius: 2,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Text(
                topHeader.toUpperCase(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220),
              child: Text(
                mainText.toUpperCase(),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: const Color(0xFF1E1E1E),
                  fontSize: (mainText.length > 15 ? 12.0 : 16.0),
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                  decoration: TextDecoration.none,
                  shadows: const [
                    Shadow(
                      color: Colors.white70,
                      offset: Offset(1, 1),
                      blurRadius: 0,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFF6B1D0E),
                borderRadius: BorderRadius.circular(4),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.15),
                    blurRadius: 2,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Text(
                footer.toUpperCase(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 8,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.0,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStickerPickerWidget() {
    final List<String> stickers = [
      '🍔', '🍕', '🍟', '🌭', '🌮', 
      '🍣', '🍜', '🥟', '🥐', '🥞', 
      '🍩', '🍰', '🍦', '🍪', '🍿', 
      '🍓', '🍑', '🥑', '🧋', '🧀'
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Select Animated Food Sticker 🤤',
                style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white54, size: 18),
                onPressed: () {
                  setState(() {
                    _messages.removeWhere((m) => m['type'] == 'sticker_picker');
                  });
                },
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: stickers.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 5,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 1.0,
            ),
            itemBuilder: (context, idx) {
              final emoji = stickers[idx];
              return AnimatedStickerItem(
                emoji: emoji,
                onTap: () {
                  setState(() {
                    _stickers.add(emoji);
                    _positions.add(const Offset(150, 180));
                    _stickerStartTimes.add(Duration.zero);
                    _stickerDurations.add(const Duration(seconds: 4));
                    _stickerScales.add(1.0);
                    _messages.removeWhere((m) => m['type'] == 'sticker_picker');
                    _waitingForStickerDurationType = true;
                    _messages.add({
                      'sender': 'ai',
                      'text': 'Sticker added! Would you like to customize the sticker display timing by specifying its Total Duration, or its exact Start & End times?',
                    });
                  });
                  _scrollToBottom();
                  _saveChatHistory();
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAlignmentPadWidget() {
    if (_aligningItemIndex == null) {
      return const SizedBox.shrink();
    }

    double currentX = 0.5;
    double currentY = 0.5;
    String displaySymbol = '📍';

    if (_aligningItemType == 'text' && _aligningItemIndex! < _texts.length) {
      final pos = _texts[_aligningItemIndex!].position;
      currentX = pos.dx;
      currentY = pos.dy;
      displaySymbol = '💬';
    } else if (_aligningItemType == 'sticker' && _aligningItemIndex! < _positions.length) {
      final pos = _positions[_aligningItemIndex!];
      currentX = pos.dx / 350.0;
      currentY = pos.dy / 220.0;
      displaySymbol = _stickers[_aligningItemIndex!];
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Text(
            'Alignment Control Pad',
            style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            'Drag the icon inside the 9:16 box to position on screen:',
            style: TextStyle(color: Colors.white54, fontSize: 10),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onPanUpdate: (details) {
              final double dx = (details.localPosition.dx / 135.0).clamp(0.0, 1.0);
              final double dy = (details.localPosition.dy / 240.0).clamp(0.0, 1.0);
              setState(() {
                if (_aligningItemType == 'text') {
                  _texts[_aligningItemIndex!].position = Offset(dx, dy);
                } else if (_aligningItemType == 'sticker') {
                  _positions[_aligningItemIndex!] = Offset(dx * 350.0, dy * 220.0);
                }
              });
            },
            onPanDown: (details) {
              final double dx = (details.localPosition.dx / 135.0).clamp(0.0, 1.0);
              final double dy = (details.localPosition.dy / 240.0).clamp(0.0, 1.0);
              setState(() {
                if (_aligningItemType == 'text') {
                  _texts[_aligningItemIndex!].position = Offset(dx, dy);
                } else if (_aligningItemType == 'sticker') {
                  _positions[_aligningItemIndex!] = Offset(dx * 350.0, dy * 220.0);
                }
              });
            },
            child: Container(
              width: 135,
              height: 240,
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.4),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFFD60A).withOpacity(0.5), width: 1.5),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Center(
                    child: Container(
                      width: 1,
                      color: Colors.white10,
                    ),
                  ),
                  Center(
                    child: Container(
                      height: 1,
                      color: Colors.white10,
                    ),
                  ),
                  Positioned(
                    left: currentX * 135.0 - 15.0,
                    top: currentY * 240.0 - 15.0,
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFD60A),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.5),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        displaySymbol,
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _showAlignmentGrid = false;
                _aligningItemIndex = null;
                _aligningItemType = null;
                _messages.add({
                  'sender': 'ai',
                  'text': 'Alignment complete! I have saved the item position. 🎯'
                });
              });
              _scrollToBottom();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFFD60A),
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            child: const Text('Done Aligning 🎯', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildSizeSliderWidget() {
    if (_resizingItemIndex == null || _resizingItemType == null) {
      return const SizedBox.shrink();
    }

    double currentValue = 1.0;
    double minVal = 0.4;
    double maxVal = 4.0;
    String displaySymbol = '📍';
    String itemName = '';

    if (_resizingItemType == 'text' && _resizingItemIndex! < _texts.length) {
      final tc = _texts[_resizingItemIndex!];
      currentValue = tc.fontSize;
      minVal = 8.0;
      maxVal = 80.0;
      displaySymbol = '💬';
      itemName = 'Text ${_resizingItemIndex! + 1}: "${tc.text}"';
    } else if (_resizingItemType == 'sticker' && _resizingItemIndex! < _stickerScales.length) {
      currentValue = _stickerScales[_resizingItemIndex!];
      minVal = 0.4;
      maxVal = 4.0;
      displaySymbol = _stickers[_resizingItemIndex!];
      itemName = 'Sticker ${_resizingItemIndex! + 1}: $displaySymbol';
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            'Size Adjustment: $displaySymbol',
            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            itemName,
            style: const TextStyle(color: Colors.white54, fontSize: 11),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Small 🔎', style: TextStyle(color: Colors.white30, fontSize: 11)),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: const Color(0xFF007AFF),
                    inactiveTrackColor: Colors.white10,
                    thumbColor: Colors.white,
                    overlayColor: const Color(0xFF007AFF).withAlpha(32),
                    valueIndicatorColor: const Color(0xFF007AFF),
                    valueIndicatorTextStyle: const TextStyle(color: Colors.white, fontSize: 10),
                  ),
                  child: Slider(
                    value: currentValue.clamp(minVal, maxVal),
                    min: minVal,
                    max: maxVal,
                    divisions: 100,
                    label: _resizingItemType == 'text' 
                        ? '${currentValue.toStringAsFixed(0)} px' 
                        : '${currentValue.toStringAsFixed(1)}x',
                    onChanged: (val) {
                      setState(() {
                        if (_resizingItemType == 'text') {
                          _texts[_resizingItemIndex!].fontSize = val;
                        } else {
                          _stickerScales[_resizingItemIndex!] = val;
                        }
                      });
                    },
                  ),
                ),
              ),
              const Text('Big 📢', style: TextStyle(color: Colors.white30, fontSize: 11)),
            ],
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2C2C2E),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () {
              setState(() {
                _showSizeGrid = false;
                _resizingItemIndex = null;
                _resizingItemType = null;
                _messages.add({
                  'sender': 'ai',
                  'text': 'Done! Updated the item size successfully. 📏',
                });
              });
              _scrollToBottom();
              _saveChatHistory();
            },
            child: const Text('Done Sizing 📏', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _playChatAudio(String url, {Duration? position}) async {
    if (url.isEmpty || _chatAudioPlayer == null) {
      debugPrint('LOGCAT_DEBUG_Music playChatAudio ignored: url is empty or player is null');
      return;
    }
    debugPrint('LOGCAT_DEBUG_Music playChatAudio requested. URL: $url, position: $position');
    setState(() {
      _isChatAudioPlaying = true;
    });

    final isLocalFile = !url.startsWith('http://') && !url.startsWith('https://');
    debugPrint('LOGCAT_DEBUG_Music isLocalFile: $isLocalFile');
    if (isLocalFile) {
      try {
        debugPrint('LOGCAT_DEBUG_Music Playing local file: $url');
        await _chatAudioPlayer!.play(DeviceFileSource(url), position: position).catchError((e) {
          debugPrint('LOGCAT_DEBUG_Music play local file error callback: $e');
        });
      } catch (e) {
        debugPrint('LOGCAT_DEBUG_Music Error playing local chat audio: $e');
      }
      return;
    }

    try {
      final cachedPath = await AudioCacheManager.instance.getCachedFilePath(url);
      final file = File(cachedPath ?? '');
      if (cachedPath != null && file.existsSync() && file.lengthSync() > 1000) {
        debugPrint('LOGCAT_DEBUG_Music Cache hit! Playing from cached file: $cachedPath');
        await _chatAudioPlayer!.play(DeviceFileSource(file.path), position: position).catchError((e) {
          debugPrint('LOGCAT_DEBUG_Music play cached file error callback: $e');
        });
      } else {
        debugPrint('LOGCAT_DEBUG_Music Cache miss! Playing directly from URL: $url');
        await _chatAudioPlayer!.play(UrlSource(url), position: position).catchError((e) {
          debugPrint('LOGCAT_DEBUG_Music play UrlSource error callback: $e');
        });
        
        debugPrint('LOGCAT_DEBUG_Music Triggering AudioCacheManager to pre-cache track: $url');
        AudioCacheManager.instance.preCacheTrack(url).then((path) {
          if (path != null) {
            debugPrint('LOGCAT_DEBUG_Music Pre-caching completed by AudioCacheManager. Path: $path');
          } else {
            debugPrint('LOGCAT_DEBUG_Music Pre-caching failed or returned null');
          }
        }).catchError((e) {
          debugPrint('LOGCAT_DEBUG_Music Pre-caching error: $e');
        });
      }
    } catch (e) {
      debugPrint('LOGCAT_DEBUG_Music Exception in playChatAudio: $e. Playing via UrlSource fallback');
      if (!mounted) return;
      await _chatAudioPlayer!.play(UrlSource(url), position: position).catchError((err) {
        debugPrint('LOGCAT_DEBUG_Music play UrlSource fallback error callback: $err');
      });
    }
  }

  void _openMusicSelectorSheet() {
    showCommonMusicPickerBottomSheet(
      context: context,
      initialSelectedSong: _selectedAudioName != null ? {
        'audioName': _selectedAudioName,
        'artistName': _selectedAudioArtist ?? 'Original Audio',
        'imageUrl': _selectedAudioImageUrl ?? '',
        'audioUrl': _selectedAudioUrl ?? '',
      } : null,
      onAudioSelected: (song) {
        _selectMusicTrack(song);
      },
    );
  }

  void _selectMusicTrack(Map<String, dynamic> song) {
    setState(() {
      _selectedAudioName = song['audioName'];
      _selectedAudioArtist = song['artistName'];
      _selectedAudioImageUrl = song['imageUrl'];
      _selectedAudioUrl = song['audioUrl'];
      _audioTrimStart = 0.0;
      _audioVideoStart = 0.0;

      // Add user selection message
      _messages.add({
        'sender': 'user',
        'text': 'Selected track "${song['audioName']}" 🎵',
      });
      _waitingForMusicTrimChoice = true;
      _messages.add({
        'sender': 'ai',
        'text': 'Excellent track choice! 🎵 Would you like to trim/cut the audio track, or keep the full song?',
      });
    });
    _scrollToBottom();
    _saveChatHistory();
  }

  Widget _buildMusicTrimmerWidget() {
    if (_selectedAudioUrl == null) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: (_selectedAudioImageUrl != null && _selectedAudioImageUrl!.isNotEmpty)
                    ? CachedNetworkImage(
                        imageUrl: _selectedAudioImageUrl!,
                        width: 44,
                        height: 44,
                        fit: BoxFit.cover,
                        progressIndicatorBuilder: (context, url, downloadProgress) => Container(
                          width: 44,
                          height: 44,
                          color: Colors.white12,
                          child: Center(
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                value: downloadProgress.progress,
                                strokeWidth: 2,
                                valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFFFD60A)),
                              ),
                            ),
                          ),
                        ),
                        errorWidget: (_, __, ___) => Container(
                          width: 44,
                          height: 44,
                          color: Colors.white12,
                          child: const Icon(Icons.music_note, color: Colors.white54, size: 20),
                        ),
                      )
                    : Container(
                        width: 44,
                        height: 44,
                        color: Colors.white12,
                        child: const Icon(Icons.music_note, color: Colors.white54, size: 20),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _selectedAudioName ?? '',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _selectedAudioArtist ?? '',
                      style: const TextStyle(color: Colors.white54, fontSize: 12),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(
                  _isChatAudioPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: Colors.white,
                ),
                onPressed: () {
                  if (_isChatAudioPlaying) {
                    _chatAudioPlayer?.pause();
                  } else {
                    final maxSeekableMs = _chatAudioDurationMs - (_musicTrimLengthSec * 1000);
                    final startMs = (_audioTrimStart * (maxSeekableMs > 0 ? maxSeekableMs : 0)).round();
                    _playChatAudio(_selectedAudioUrl!, position: Duration(milliseconds: startMs));
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Audio Trim Start (Scroll/Slide to choose offset):',
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
          const SizedBox(height: 12),
          // Custom crop trim window styled exactly like user screenshot
          LayoutBuilder(
            builder: (context, constraints) {
              return Container(
                height: 60,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.black38,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white10, width: 0.5),
                ),
                child: Stack(
                  children: [
                    // Simulated audio waveform bars
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: List.generate(35, (index) {
                            final heights = [15, 25, 35, 20, 10, 30, 45, 15, 25, 40, 20, 30, 10, 25, 35, 15, 20, 30, 45, 15, 25, 40, 20, 35, 10, 30, 25, 15, 40, 20, 30, 15, 25, 35, 20];
                            final h = heights[index % heights.length];
                            return Container(
                              width: 3,
                              height: h.toDouble(),
                              decoration: BoxDecoration(
                                color: Colors.white24,
                                borderRadius: BorderRadius.circular(1.5),
                              ),
                            );
                          }),
                        ),
                      ),
                    ),
                    // Draggable yellow selector frame & Playback see indicator
                    LayoutBuilder(
                      builder: (context, innerConstraints) {
                        final double trackWidth = innerConstraints.maxWidth;
                        final double totalAudioDurationSec = _chatAudioDurationMs > 0 ? _chatAudioDurationMs / 1000.0 : 30.0;
                        final double frameWidth = ((_musicTrimLengthSec / totalAudioDurationSec) * trackWidth).clamp(40.0, trackWidth);
                        
                        final double maxLeft = trackWidth - frameWidth;
                        final double currentLeft = _audioTrimStart * maxLeft;

                        final double currentPosSec = _chatAudioCurrentPosMs / 1000.0;
                        final double playPositionLeft = (currentPosSec / totalAudioDurationSec) * trackWidth;

                        return Stack(
                          children: [
                            // White playback see indicator vertical line
                            if (playPositionLeft >= 0 && playPositionLeft <= trackWidth)
                              Positioned(
                                left: playPositionLeft,
                                top: 0,
                                bottom: 0,
                                child: Container(
                                  width: 2,
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    boxShadow: [
                                      BoxShadow(color: Colors.white30, blurRadius: 4, spreadRadius: 1),
                                    ],
                                  ),
                                ),
                              ),
                            // Yellow trim crop frame
                            Positioned(
                              left: currentLeft,
                              top: 0,
                              bottom: 0,
                              width: frameWidth,
                              child: GestureDetector(
                                onHorizontalDragUpdate: (details) {
                                  setState(() {
                                    double newLeft = currentLeft + details.delta.dx;
                                    newLeft = newLeft.clamp(0.0, maxLeft);
                                    _audioTrimStart = maxLeft > 0 ? newLeft / maxLeft : 0.0;
                                    final maxSeekableMs = _chatAudioDurationMs - (_musicTrimLengthSec * 1000);
                                    final targetMs = (_audioTrimStart * (maxSeekableMs > 0 ? maxSeekableMs : 0)).round();
                                    _chatAudioPlayer?.seek(Duration(milliseconds: targetMs));
                                  });
                                },
                                child: Container(
                                  decoration: BoxDecoration(
                                    border: Border.symmetric(
                                      horizontal: BorderSide(color: const Color(0xFFFFD60A), width: 2.5),
                                    ),
                                    color: const Color(0xFFFFD60A).withOpacity(0.08),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      // Left yellow thick vertical handle
                                      Container(
                                        width: 8,
                                        height: double.infinity,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFFFFD60A),
                                          borderRadius: BorderRadius.only(
                                            topLeft: Radius.circular(4),
                                            bottomLeft: Radius.circular(4),
                                          ),
                                        ),
                                        child: const Center(
                                          child: Icon(Icons.drag_indicator, color: Colors.black, size: 10),
                                        ),
                                      ),
                                      // Right yellow thick vertical handle
                                      Container(
                                        width: 8,
                                        height: double.infinity,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFFFFD60A),
                                          borderRadius: BorderRadius.only(
                                            topRight: Radius.circular(4),
                                            bottomRight: Radius.circular(4),
                                          ),
                                        ),
                                        child: const Center(
                                          child: Icon(Icons.drag_indicator, color: Colors.black, size: 10),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Start Offset: 0.0s', style: TextStyle(color: Colors.white30, fontSize: 10)),
              Text(
                'Trim Point: ${(_audioTrimStart * (_chatAudioDurationMs / 1000.0)).toStringAsFixed(1)}s',
                style: const TextStyle(color: Color(0xFFFFD60A), fontSize: 11, fontWeight: FontWeight.bold),
              ),
              Text(
                'End: ${((_audioTrimStart * (_chatAudioDurationMs - (_musicTrimLengthSec * 1000)) + (_musicTrimLengthSec * 1000)) / 1000.0).clamp(0.0, _chatAudioDurationMs / 1000.0).toStringAsFixed(1)}s',
                style: const TextStyle(color: Colors.white30, fontSize: 10),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Center(
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF34C759),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              icon: const Icon(Icons.cut, size: 16),
              label: const Text('Done Cutting ✂️'),
              onPressed: () {
                _chatAudioPlayer?.pause();
                _sendMessage('done cutting');
              },
            ),
          ),
        ],
      ),
    );
  }
}
