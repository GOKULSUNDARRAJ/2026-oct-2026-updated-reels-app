part of '../../edit_reel_screen.dart';

extension EditReelTextEditorPart on _EditReelScreenState {
  void _openTextDialog({TextClip? clip}) {
    _slideController.reverse();
    setState(() {
      _wasInTimelineModeBeforeEditing = _isTimelineMode;
      _isTimelineMode = false;
      if (clip == null) {
        final remainingMs = (_totalDuration - _playheadTime).inMilliseconds;
        final int durMs = remainingMs > 500 ? remainingMs.clamp(500, 4000) : (_totalDuration.inMilliseconds > 500 ? _totalDuration.inMilliseconds : 1000);
        final newClip = TextClip(
          id: 'text_${DateTime.now().millisecondsSinceEpoch}',
          text: '',
          startTime: _playheadTime < _totalDuration ? _playheadTime : Duration.zero,
          duration: Duration(milliseconds: durMs),
          position: const Offset(0.22, 0.40),
          color: Colors.white,
          fontSize: 28.0,
          fontFamily: 'Modern',
          hasBackground: false,
          effect: 'None',
          animation: 'None',
          alignment: TextAlign.center,
        );
        _textClips.add(newClip);
        clip = newClip;
      }
      final targetClip = clip!;
      _editingTextClip = targetClip;
      _currentStyledRanges = targetClip.styledRanges.map((r) => StyledTextRange(
        start: r.start,
        end: r.end,
        color: r.color,
        fontFamily: r.fontFamily,
        fontSize: r.fontSize,
        fontWeight: r.fontWeight,
        fontStyle: r.fontStyle,
        hasBackground: r.hasBackground,
      )).toList();
      _textEditingController.styledRanges = List.from(_currentStyledRanges);
      _textEditingController.text = targetClip.text;
      _selectedTextColor = targetClip.color;
      _selectedTextSize = targetClip.fontSize;
      _selectedFontFamily = targetClip.fontFamily;
      _selectedTextHasBg = targetClip.hasBackground;
      _selectedTextAlign = targetClip.alignment;
      _selectedTextEffect = targetClip.effect;
      _selectedTextAnimation = targetClip.animation;
      _textEditingController.baseFontFamily = _selectedFontFamily;
      _textEditingController.globalEffect = _selectedTextEffect;
      _textEditingController.baseStyle = _getTextStyle(
        _selectedFontFamily,
        _selectedTextSize,
        _selectedTextHasBg
            ? (_selectedTextColor == Colors.white || _selectedTextColor == Colors.yellow
                ? Colors.black
                : Colors.white)
            : _selectedTextColor,
        effect: _selectedTextEffect,
      );
      _activeTextPanel = 'keyboard';
      _isTextEditingActive = true;
    });
    _textFocusNode.requestFocus();
  }

  void _cycleAlignment() {
    setState(() {
      if (_selectedTextAlign == TextAlign.center) {
        _selectedTextAlign = TextAlign.left;
      } else if (_selectedTextAlign == TextAlign.left) {
        _selectedTextAlign = TextAlign.right;
      } else {
        _selectedTextAlign = TextAlign.center;
      }
    });
  }

  void _applyPartialStyleToSelection({
    Color? color,
    String? fontFamily,
    double? fontSize,
    FontWeight? fontWeight,
    FontStyle? fontStyle,
    bool? hasBg,
  }) {
    final selection = _textEditingController.selection;
    if (selection.isValid && !selection.isCollapsed) {
      final int start = selection.start;
      final int end = selection.end;

      StyledTextRange? existing;
      for (final r in _currentStyledRanges) {
        if (r.start == start && r.end == end) {
          existing = r;
          break;
        }
      }

      if (existing != null) {
        if (color != null) existing.color = color;
        if (fontFamily != null) existing.fontFamily = fontFamily;
        if (fontSize != null) existing.fontSize = fontSize;
        if (fontWeight != null) existing.fontWeight = fontWeight;
        if (fontStyle != null) existing.fontStyle = fontStyle;
        if (hasBg != null) existing.hasBackground = hasBg;
      } else {
        _currentStyledRanges.add(StyledTextRange(
          start: start,
          end: end,
          color: color,
          fontFamily: fontFamily,
          fontSize: fontSize,
          fontWeight: fontWeight,
          fontStyle: fontStyle,
          hasBackground: hasBg,
        ));
      }

      setState(() {
        _textEditingController.styledRanges = List.from(_currentStyledRanges);
      });
    } else {
      setState(() {
        if (color != null) _selectedTextColor = color;
        if (fontFamily != null) _selectedFontFamily = fontFamily;
        if (fontSize != null) _selectedTextSize = fontSize;
        if (hasBg != null) _selectedTextHasBg = hasBg;
        _textEditingController.baseFontFamily = _selectedFontFamily;
        _textEditingController.baseStyle = _getTextStyle(
          _selectedFontFamily,
          _selectedTextSize,
          _selectedTextHasBg
              ? (_selectedTextColor == Colors.white || _selectedTextColor == Colors.yellow
                  ? Colors.black
                  : Colors.white)
              : _selectedTextColor,
          effect: _selectedTextEffect,
        );
      });
    }
  }

  void _saveTextEditing() {
    _pushUndoState();
    final text = _textEditingController.text.trim();
    if (text.isEmpty) {
      if (_editingTextClip != null) {
        setState(() {
          _textClips.removeWhere((c) => c.id == _editingTextClip!.id);
          _selectedTextClipId = null;
        });
      }
    } else {
      setState(() {
        if (_editingTextClip != null) {
          _editingTextClip!.text = text;
          _editingTextClip!.color = _selectedTextColor;
          _editingTextClip!.fontSize = _selectedTextSize;
          _editingTextClip!.fontFamily = _selectedFontFamily;
          _editingTextClip!.hasBackground = _selectedTextHasBg;
          _editingTextClip!.alignment = _selectedTextAlign;
          _editingTextClip!.effect = _selectedTextEffect;
          _editingTextClip!.animation = _selectedTextAnimation;
          _editingTextClip!.styledRanges = List.from(_currentStyledRanges);
        } else {
          final newClip = TextClip(
            id: 'text_${DateTime.now().millisecondsSinceEpoch}',
            text: text,
            startTime: _playheadTime,
            duration: const Duration(seconds: 4),
            position: const Offset(0.22, 0.40),
            color: _selectedTextColor,
            fontSize: _selectedTextSize,
            fontFamily: _selectedFontFamily,
            hasBackground: _selectedTextHasBg,
            alignment: _selectedTextAlign,
            effect: _selectedTextEffect,
            animation: _selectedTextAnimation,
            styledRanges: List.from(_currentStyledRanges),
          );
          _textClips.add(newClip);
          _selectedTextClipId = newClip.id;
        }
      });
    }
    setState(() {
      _isTextEditingActive = false;
      _isFontSelectorOpen = false;
      _editingTextClip = null;
      if (_wasInTimelineModeBeforeEditing) {
        _isTimelineMode = true;
        _slideController.forward();
        _wasInTimelineModeBeforeEditing = false;
      } else {
        _isTimelineMode = false;
        _slideController.reverse();
      }
      _isVideoSelected = false;
    });

    debugPrint('[TextLifecycle] SCREEN = EDIT');
    debugPrint('[TextLifecycle] textClipCount = ${_textClips.length}');
    for (final c in _textClips) {
      debugPrint('[TextSync] fontFamily = ${c.fontFamily}');
      debugPrint('[TextSync] fontSize = ${c.fontSize}');
      debugPrint('[TextSync] textColor = ${c.color.value}');
      debugPrint('[TextSync] style = ${c.fontFamily}');
      debugPrint('[TextSync] effect = ${c.effect}');
      debugPrint('[TextSync] animation = ${c.animation}');
      debugPrint('[TextSync] position = (${c.position.dx}, ${c.position.dy})');
      debugPrint('[TextSync] scale = ${c.scale}');
      debugPrint('[TextSync] rotation = ${c.rotation}');
    }

    _notifyRenderManager();
  }

  Widget _buildInstagramVerticalTextSizeSlider() {
    const double minSize = 12.0;
    const double maxSize = 72.0;

    return Positioned(
      left: 16,
      top: 140,
      width: 40,
      height: 180,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final double trackHeight = constraints.maxHeight;
          final double normalizedValue = ((_selectedTextSize - minSize) / (maxSize - minSize)).clamp(0.0, 1.0);
          final double thumbY = (1.0 - normalizedValue) * (trackHeight - 22.0);

          void updateSizeFromLocalY(double localY) {
            final double clampedY = localY.clamp(11.0, trackHeight - 11.0);
            final double fraction = 1.0 - ((clampedY - 11.0) / (trackHeight - 22.0));
            final double newSize = minSize + (fraction * (maxSize - minSize));
            setState(() {
              _selectedTextSize = newSize.clamp(minSize, maxSize);
            });
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragDown: (details) => updateSizeFromLocalY(details.localPosition.dy),
            onVerticalDragUpdate: (details) => updateSizeFromLocalY(details.localPosition.dy),
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                // Compact Tapered Wedge Track
                Center(
                  child: CustomPaint(
                    size: Size(16, trackHeight),
                    painter: InstagramSliderTrackPainter(),
                  ),
                ),

                // Solid White Circular Thumb
                Positioned(
                  top: thumbY,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.4),
                          blurRadius: 5,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildTextEditingOverlay() {
    final double screenWidth = MediaQuery.of(context).size.width;

    _textEditingController.baseStyle = _getTextStyle(
      _selectedFontFamily,
      _selectedTextSize,
      _selectedTextHasBg
          ? (_selectedTextColor == Colors.white || _selectedTextColor == Colors.yellow
              ? Colors.black
              : Colors.white)
          : _selectedTextColor,
      effect: _selectedTextEffect,
    );
    _textEditingController.baseFontFamily = _selectedFontFamily;
    _textEditingController.globalEffect = _selectedTextEffect;
    _textEditingController.styledRanges = List.from(_currentStyledRanges);

    return Material(
      color: Colors.transparent, // Let player Stack show through!
      child: SafeArea(
        child: Stack(
          children: [
            // Background tap keeps keyboard focus open only when in keyboard tab
            Positioned.fill(
              child: GestureDetector(
                onTap: () {
                  if (_activeTextPanel == 'keyboard') {
                    _textFocusNode.requestFocus();
                  } else {
                    _textFocusNode.unfocus();
                    FocusScope.of(context).unfocus();
                  }
                },
                child: Container(
                  color: Colors.transparent,
                ),
              ),
            ),

            // Top Center Active Editing Input Field (Instagram / TikTok Style)
            Positioned(
              top: 75,
              left: 16,
              right: 16,
              child: Center(
                child: LiveTextAnimationPreview(
                  animation: _selectedTextAnimation,
                  child: IntrinsicWidth(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minWidth: 80, maxWidth: screenWidth - 32),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: _selectedTextHasBg ? _selectedTextColor : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Theme(
                          data: Theme.of(context).copyWith(
                            textSelectionTheme: const TextSelectionThemeData(
                              cursorColor: Color(0xFFEF0028),
                              selectionColor: Color(0x66EF0028),
                              selectionHandleColor: Color(0xFFEF0028),
                            ),
                          ),
                          child: TextField(
                            controller: _textEditingController,
                            focusNode: _textFocusNode,
                            autofocus: false,
                            readOnly: _activeTextPanel != 'keyboard',
                            enableInteractiveSelection: true,
                            showCursor: _activeTextPanel == 'keyboard',
                            cursorColor: const Color(0xFFEF0028),
                            cursorWidth: 2.0,
                            cursorRadius: const Radius.circular(1.0),
                            textAlign: _selectedTextAlign,
                            maxLines: null,
                            keyboardType: TextInputType.multiline,
                            style: _getTextStyle(
                              _selectedFontFamily,
                              _selectedTextSize,
                              _selectedTextHasBg
                                  ? (_selectedTextColor == Colors.white || _selectedTextColor == Colors.yellow
                                      ? Colors.black
                                      : Colors.white)
                                  : _selectedTextColor,
                              effect: _selectedTextEffect,
                            ),
                            decoration: const InputDecoration(
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                              isDense: true,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Done button in top-right
            Positioned(
              top: 16,
              right: 16,
              child: GestureDetector(
                onTap: _saveTextEditing,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.3),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Text(
                    'Done',
                    style: TextStyle(
                      color: Colors.black,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),

            // Left Instagram-style vertical text size slider
            _buildInstagramVerticalTextSizeSlider(),

            // Bottom control panel (toolbar + selection row/grid - FIXED HEIGHT 460)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                height: 460,
                decoration: BoxDecoration(
                  color: const Color(0xFF1C1C1E),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(16),
                    topRight: Radius.circular(16),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.4),
                      blurRadius: 10,
                      offset: const Offset(0, -2),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    // Handle line divider like Instagram bottom sheet
                    const SizedBox(height: 8),
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Toolbar Row
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          // Keyboard button
                          IconButton(
                            icon: Icon(
                              Icons.keyboard_rounded,
                              color: _activeTextPanel == 'keyboard' ? const Color(0xFFFFD60A) : Colors.white70,
                              size: 24,
                            ),
                            onPressed: () {
                              setState(() {
                                _activeTextPanel = 'keyboard';
                              });
                              _textFocusNode.requestFocus();
                              SystemChannels.textInput.invokeMethod('TextInput.show');
                            },
                          ),

                          // Aa Font selector button
                          GestureDetector(
                            onTap: () {
                              SystemChannels.textInput.invokeMethod('TextInput.hide');
                              _textFocusNode.unfocus();
                              FocusScope.of(context).unfocus();
                              setState(() {
                                _activeTextPanel = 'font';
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: _activeTextPanel == 'font' ? Colors.white24 : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: _activeTextPanel == 'font' ? const Color(0xFFFFD60A) : Colors.white30,
                                  width: _activeTextPanel == 'font' ? 1.5 : 1.0,
                                ),
                              ),
                              child: Text(
                                'Aa',
                                style: TextStyle(
                                  color: _activeTextPanel == 'font' ? Colors.white : Colors.white70,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ),

                          // Color Wheel
                          GestureDetector(
                            onTap: () {
                              SystemChannels.textInput.invokeMethod('TextInput.hide');
                              _textFocusNode.unfocus();
                              FocusScope.of(context).unfocus();
                              setState(() {
                                _activeTextPanel = 'color';
                              });
                            },
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: const SweepGradient(
                                  colors: [Colors.red, Colors.yellow, Colors.green, Colors.blue, Colors.purple, Colors.red],
                                ),
                                border: Border.all(
                                  color: _activeTextPanel == 'color' ? const Color(0xFFFFD60A) : Colors.transparent,
                                  width: 2.0,
                                ),
                              ),
                            ),
                          ),

                          // Text Animation //A button
                          GestureDetector(
                            onTap: () {
                              SystemChannels.textInput.invokeMethod('TextInput.hide');
                              _textFocusNode.unfocus();
                              FocusScope.of(context).unfocus();
                              setState(() {
                                _activeTextPanel = 'animation';
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: _activeTextPanel == 'animation' ? Colors.white24 : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: _activeTextPanel == 'animation' ? const Color(0xFFFFD60A) : Colors.white30,
                                  width: _activeTextPanel == 'animation' ? 1.5 : 1.0,
                                ),
                              ),
                              child: Text(
                                '//A',
                                style: TextStyle(
                                  color: _activeTextPanel == 'animation' ? Colors.white : Colors.white70,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ),

                          // Text Effect Outline button
                          GestureDetector(
                            onTap: () {
                              SystemChannels.textInput.invokeMethod('TextInput.hide');
                              _textFocusNode.unfocus();
                              FocusScope.of(context).unfocus();
                              setState(() {
                                _activeTextPanel = 'effect';
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: _activeTextPanel == 'effect' ? Colors.white24 : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: _activeTextPanel == 'effect' ? const Color(0xFFFFD60A) : Colors.white30,
                                  width: _activeTextPanel == 'effect' ? 1.5 : 1.0,
                                ),
                              ),
                              child: Stack(
                                children: [
                                  Text(
                                    'A',
                                    style: TextStyle(
                                      color: _activeTextPanel == 'effect' ? Colors.white : Colors.white70,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      shadows: [
                                        Shadow(
                                          blurRadius: 4.0,
                                          color: _activeTextPanel == 'effect' ? const Color(0xFFFFD60A) : Colors.black87,
                                          offset: const Offset(1.0, 1.0),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          // Background Toggle
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _selectedTextHasBg = !_selectedTextHasBg;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: _selectedTextHasBg ? Colors.white : Colors.transparent,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: Colors.white70, width: 1.5),
                              ),
                              child: Text(
                                'A',
                                style: TextStyle(
                                  color: _selectedTextHasBg ? Colors.black : Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),

                          // Alignment Toggle
                          GestureDetector(
                            onTap: _cycleAlignment,
                            child: Padding(
                              padding: const EdgeInsets.all(4.0),
                              child: Icon(
                                _selectedTextAlign == TextAlign.left
                                    ? Icons.format_align_left_rounded
                                    : _selectedTextAlign == TextAlign.right
                                        ? Icons.format_align_right_rounded
                                        : Icons.format_align_center_rounded,
                                color: Colors.white70,
                                size: 24,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(color: Colors.white10, height: 1),

                    // Selector Body based on activeTextPanel (Expanded inside 380px fixed height container)
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          if (_activeTextPanel == 'font') {
                            return Padding(
                              padding: const EdgeInsets.all(12),
                              child: GridView.count(
                                crossAxisCount: 2,
                                childAspectRatio: 2.8,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 10,
                                children: _textFonts.map((fontStyle) {
                                  final bool isSelected = _selectedFontFamily == fontStyle;
                                  return GestureDetector(
                                    onTap: () {
                                      _applyPartialStyleToSelection(fontFamily: fontStyle);
                                    },
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: isSelected ? Colors.white12 : Colors.white.withOpacity(0.04),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: isSelected ? const Color(0xFFFFD60A) : Colors.transparent,
                                          width: 1.5,
                                        ),
                                      ),
                                      child: Center(
                                        child: Text(
                                          fontStyle,
                                          style: _getTextStyle(fontStyle, 15, Colors.white),
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            );
                          } else if (_activeTextPanel == 'color') {
                            final hsv = HSVColor.fromColor(_selectedTextColor);
                            return Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                children: [
                                  // Solid colors row
                                  SizedBox(
                                    height: 40,
                                    child: ListView(
                                      scrollDirection: Axis.horizontal,
                                      children: [
                                        const Padding(
                                          padding: EdgeInsets.symmetric(horizontal: 6),
                                          child: Icon(Icons.colorize_rounded, color: Colors.white70, size: 20),
                                        ),
                                        ..._textColors.map((color) {
                                          final bool isSel = _selectedTextColor == color;
                                          return GestureDetector(
                                            onTap: () {
                                              _applyPartialStyleToSelection(color: color);
                                            },
                                            child: Container(
                                              margin: const EdgeInsets.symmetric(horizontal: 6),
                                              width: 28,
                                              height: 28,
                                              decoration: BoxDecoration(
                                                color: color,
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: isSel ? Colors.white : Colors.white38,
                                                  width: isSel ? 2.5 : 1.0,
                                                ),
                                              ),
                                            ),
                                          );
                                        }),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  // Hue Slider row
                                  Row(
                                    children: [
                                      const SizedBox(
                                        width: 24,
                                        child: Text('H', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 12)),
                                      ),
                                      Expanded(
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            Container(
                                              height: 6,
                                              decoration: BoxDecoration(
                                                borderRadius: BorderRadius.circular(3),
                                                gradient: const LinearGradient(
                                                  colors: [
                                                    Colors.red,
                                                    Colors.yellow,
                                                    Colors.green,
                                                    Colors.cyan,
                                                    Colors.blue,
                                                    Colors.purple,
                                                    Colors.red,
                                                  ],
                                                ),
                                              ),
                                            ),
                                            SliderTheme(
                                              data: SliderTheme.of(context).copyWith(
                                                activeTrackColor: Colors.transparent,
                                                inactiveTrackColor: Colors.transparent,
                                                thumbColor: Colors.white,
                                                overlayShape: const RoundSliderOverlayShape(overlayRadius: 8),
                                              ),
                                              child: Slider(
                                                value: hsv.hue,
                                                min: 0.0,
                                                max: 360.0,
                                                onChanged: (val) {
                                                  setState(() {
                                                    _selectedTextColor = hsv.withHue(val).toColor();
                                                  });
                                                },
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  // Saturation Slider row
                                  Row(
                                    children: [
                                      const SizedBox(
                                        width: 24,
                                        child: Text('S', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 12)),
                                      ),
                                      Expanded(
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            Container(
                                              height: 6,
                                              decoration: BoxDecoration(
                                                borderRadius: BorderRadius.circular(3),
                                                gradient: LinearGradient(
                                                  colors: [
                                                    Colors.grey,
                                                    HSVColor.fromAHSV(1.0, hsv.hue, 1.0, 1.0).toColor(),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            SliderTheme(
                                              data: SliderTheme.of(context).copyWith(
                                                activeTrackColor: Colors.transparent,
                                                inactiveTrackColor: Colors.transparent,
                                                thumbColor: Colors.white,
                                                overlayShape: const RoundSliderOverlayShape(overlayRadius: 8),
                                              ),
                                              child: Slider(
                                                value: hsv.saturation,
                                                min: 0.0,
                                                max: 1.0,
                                                onChanged: (val) {
                                                  setState(() {
                                                    _selectedTextColor = hsv.withSaturation(val).toColor();
                                                  });
                                                },
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  // Value/Brightness Slider row
                                  Row(
                                    children: [
                                      const SizedBox(
                                        width: 24,
                                        child: Text('B', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 12)),
                                      ),
                                      Expanded(
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            Container(
                                              height: 6,
                                              decoration: BoxDecoration(
                                                borderRadius: BorderRadius.circular(3),
                                                gradient: LinearGradient(
                                                  colors: [
                                                    Colors.black,
                                                    HSVColor.fromAHSV(1.0, hsv.hue, hsv.saturation, 1.0).toColor(),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            SliderTheme(
                                              data: SliderTheme.of(context).copyWith(
                                                activeTrackColor: Colors.transparent,
                                                inactiveTrackColor: Colors.transparent,
                                                thumbColor: Colors.white,
                                                overlayShape: const RoundSliderOverlayShape(overlayRadius: 8),
                                              ),
                                              child: Slider(
                                                value: hsv.value,
                                                min: 0.0,
                                                max: 1.0,
                                                onChanged: (val) {
                                                  setState(() {
                                                    _selectedTextColor = hsv.withValue(val).toColor();
                                                  });
                                                },
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          } else if (_activeTextPanel == 'animation') {
                            return Padding(
                              padding: const EdgeInsets.all(12),
                              child: GridView.count(
                                crossAxisCount: 2,
                                childAspectRatio: 2.8,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 10,
                                children: _textAnimations.map((anim) {
                                  final bool isSelected = _selectedTextAnimation == anim;
                                  IconData animIcon = Icons.play_arrow_rounded;
                                  if (anim == 'None') animIcon = Icons.block_flipped;
                                  if (anim == 'Typewriter') animIcon = Icons.keyboard_alt_outlined;
                                  if (anim == 'Pop') animIcon = Icons.bolt_rounded;
                                  if (anim == 'Jump') animIcon = Icons.arrow_upward_rounded;
                                  if (anim == 'Step By Step') animIcon = Icons.format_list_numbered_rounded;
                                  if (anim == 'Slide') animIcon = Icons.swipe_left_rounded;
                                  if (anim == 'Fade') animIcon = Icons.blur_on_rounded;
                                  if (anim == 'Zoom') animIcon = Icons.zoom_in_rounded;

                                  return GestureDetector(
                                    onTap: () {
                                      setState(() {
                                        _selectedTextAnimation = anim;
                                      });
                                    },
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: isSelected ? Colors.white12 : Colors.white.withOpacity(0.04),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: isSelected ? const Color(0xFFFFD60A) : Colors.transparent,
                                          width: 1.5,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            animIcon,
                                            color: isSelected ? const Color(0xFFFFD60A) : Colors.white70,
                                            size: 20,
                                          ),
                                          const SizedBox(width: 10),
                                          Text(
                                            anim,
                                            style: TextStyle(
                                              color: isSelected ? const Color(0xFFFFD60A) : Colors.white,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            );
                          } else if (_activeTextPanel == 'effect') {
                            return Padding(
                              padding: const EdgeInsets.all(12),
                              child: GridView.count(
                                crossAxisCount: 2,
                                childAspectRatio: 2.8,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 10,
                                children: _textEffects.map((eff) {
                                  final bool isSelected = _selectedTextEffect == eff;
                                  return GestureDetector(
                                    onTap: () {
                                      setState(() {
                                        _selectedTextEffect = eff;
                                        _textEditingController.globalEffect = eff;
                                        _textEditingController.baseStyle = _getTextStyle(
                                          _selectedFontFamily,
                                          _selectedTextSize,
                                          _selectedTextHasBg
                                              ? (_selectedTextColor == Colors.white || _selectedTextColor == Colors.yellow
                                                  ? Colors.black
                                                  : Colors.white)
                                              : _selectedTextColor,
                                          effect: eff,
                                        );
                                      });
                                    },
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: isSelected ? Colors.white12 : Colors.white.withOpacity(0.04),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: isSelected ? const Color(0xFFFFD60A) : Colors.transparent,
                                          width: 1.5,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            'Aa',
                                            style: _getTextStyle(
                                              'Modern Bold',
                                              20,
                                              isSelected ? const Color(0xFFFFD60A) : Colors.white,
                                              effect: eff,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Text(
                                            eff,
                                            style: TextStyle(
                                              color: isSelected ? const Color(0xFFFFD60A) : Colors.white,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            );
                          } else {
                            return const Center(
                              child: Text(
                                'Tap top buttons to edit font, color, animation or effect',
                                style: TextStyle(color: Colors.white38, fontSize: 12),
                              ),
                            );
                          }
                        },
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
}
