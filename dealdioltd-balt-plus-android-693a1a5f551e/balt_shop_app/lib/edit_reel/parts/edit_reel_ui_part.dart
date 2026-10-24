part of '../../edit_reel_screen.dart';

extension EditReelUiPart on _EditReelScreenState {
  Widget _buildPreviewVideoArea(BuildContext context, double statusBarHeight, double bottomPadding) {
    return Positioned.fill(
      child: AnimatedBuilder(
        animation: Listenable.merge([_slideController, _musicPickerController, _musicExpansionController]),
        builder: (context, child) {
          final double animVal = _slideController.value;
          final double musicVal = _musicCurveAnimation.value;
          final double expandVal = _musicExpansionAnimation.value;

          final double baseScale = 1.0 - (animVal * 0.42); // 1.0 -> 0.58
          const double targetMusicScale = 0.31;
          final double currentScale = ui.lerpDouble(baseScale, targetMusicScale, musicVal)!;

          final double baseTopPadding = statusBarHeight + 10.0 + (animVal * 10.0);
          final double targetTopPadding = statusBarHeight + 46.0;
          final double currentTopPadding = ui.lerpDouble(baseTopPadding, targetTopPadding, musicVal)!;

          final double baseBottomPadding = 90.0 * (1.0 - animVal);
          final double currentBottomPadding = (1.0 - musicVal) * baseBottomPadding;

          final double cornerRadius = ui.lerpDouble(20.0, 16.0, musicVal)!;
          final double previewOpacity = (1.0 - expandVal).clamp(0.0, 1.0);

          return Opacity(
            opacity: previewOpacity,
            child: Transform.scale(
              scale: currentScale,
              alignment: Alignment.topCenter,
              child: Padding(
                padding: EdgeInsets.only(
                  top: currentTopPadding,
                  bottom: currentBottomPadding,
                ),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(cornerRadius),
                    child: child,
                  ),
                ),
              ),
            ),
          );
        },
        child: AspectRatio(
          aspectRatio: 9 / 16,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (_musicPickerController.value > 0.5) {
                if (_isMusicExpanded) {
                  _collapseMusicPicker();
                } else {
                  _closeMusicPicker();
                }
              }
            },
            onScaleStart: (details) {
              if (_musicPickerController.value > 0.05) return;
              _scaleStartFocalPoint = details.localFocalPoint;
              _slideDragStartValue = _slideController.value;
              _dragTotalDisplacement = 0.0;
              _horizontalSwipeDistance = 0.0;
              _isHorizontalSwipeGesture = false;
              _isVerticalDragGesture = false;
              _hasSwitchedFilterInCurrentSwipe = false;
              if (details.pointerCount > 1) {
                _onInteractionStart(isOverlayDrag: false);
                _gestureStartOffset = _videoOffset;
                _gestureBaseScale = _videoScale;
                _gestureBaseRotation = _videoRotation;
                _gestureStartFocalPoint = details.localFocalPoint;
              }
            },
            onScaleUpdate: (details) {
              if (_musicPickerController.value > 0.05) return;
                if (details.pointerCount > 1) {
                  // Two-finger Pinch Zoom & Rotate
                  _onInteractionStart(isOverlayDrag: false);
                  setState(() {
                    final Offset translation = details.localFocalPoint - _gestureStartFocalPoint;
                    _videoOffset = _gestureStartOffset + translation;
                    final double maxOffsetLimitX = 250.0 * _videoScale;
                    final double maxOffsetLimitY = 400.0 * _videoScale;
                    _videoOffset = Offset(
                      _videoOffset.dx.clamp(-maxOffsetLimitX, maxOffsetLimitX),
                      _videoOffset.dy.clamp(-maxOffsetLimitY, maxOffsetLimitY),
                    );
                    _videoScale = (_gestureBaseScale * details.scale).clamp(0.5, 4.0);
                    _videoRotation = _gestureBaseRotation + details.rotation;
                    if (_selectedVideoClipId != null) {
                      for (final c in _videoClips) {
                        if (c.id == _selectedVideoClipId) {
                          c.scale = _videoScale;
                          c.rotation = _videoRotation;
                          c.offset = _videoOffset;
                        }
                      }
                    } else if (_isTimelineMode && _currentPlayingVideoClip != null) {
                      _currentPlayingVideoClip!.scale = _videoScale;
                      _currentPlayingVideoClip!.rotation = _videoRotation;
                      _currentPlayingVideoClip!.offset = _videoOffset;
                    } else {
                      for (final c in _videoClips) {
                        c.scale = _videoScale;
                        c.rotation = _videoRotation;
                        c.offset = _videoOffset;
                      }
                    }
                  });
                } else if (details.pointerCount == 1) {
                  final double totalDx = details.localFocalPoint.dx - _scaleStartFocalPoint.dx;
                  final double totalDy = details.localFocalPoint.dy - _scaleStartFocalPoint.dy;

                  if (!_isHorizontalSwipeGesture && !_isVerticalDragGesture) {
                    if (totalDx.abs() > 10.0 && totalDx.abs() > totalDy.abs() * 1.15) {
                      _isHorizontalSwipeGesture = true;
                    } else if (totalDy.abs() > 10.0 && totalDy.abs() > totalDx.abs() * 1.15) {
                      _isVerticalDragGesture = true;
                    }
                  }

                  if (_isHorizontalSwipeGesture) {
                    _horizontalSwipeDistance += details.focalPointDelta.dx;
                    if (!_hasSwitchedFilterInCurrentSwipe && _horizontalSwipeDistance.abs() >= 36.0) {
                      _hasSwitchedFilterInCurrentSwipe = true;
                      // Swipe left (dx < 0) -> next filter (+1), Swipe right (dx > 0) -> previous filter (-1)
                      _cycleFilterBySwipe(_horizontalSwipeDistance < 0 ? 1 : -1);
                      _horizontalSwipeDistance = 0.0;
                    } else if (_hasSwitchedFilterInCurrentSwipe && _horizontalSwipeDistance.abs() >= 95.0) {
                      _cycleFilterBySwipe(_horizontalSwipeDistance < 0 ? 1 : -1);
                      _horizontalSwipeDistance = 0.0;
                    }
                  } else if (_isVerticalDragGesture) {
                    if (_isTimelineMode) {
                      _handleCloseDragUpdate(DragUpdateDetails(
                        sourceTimeStamp: details.sourceTimeStamp,
                        globalPosition: details.focalPoint,
                        localPosition: details.localFocalPoint,
                        delta: details.focalPointDelta,
                      ));
                    } else {
                      _handleExternalVerticalDragUpdate(DragUpdateDetails(
                        sourceTimeStamp: details.sourceTimeStamp,
                        globalPosition: details.focalPoint,
                        localPosition: details.localFocalPoint,
                        delta: details.focalPointDelta,
                      ));
                    }
                  }
                }
              },
              onScaleEnd: (details) {
                _onInteractionEnd();
                if (_musicPickerController.value > 0.05) return;
                if (_isHorizontalSwipeGesture) {
                  final double vx = details.velocity.pixelsPerSecond.dx;
                  if (!_hasSwitchedFilterInCurrentSwipe && (vx.abs() > 180.0 || _horizontalSwipeDistance.abs() > 20.0)) {
                    final bool swipeLeft = vx.abs() > 180.0 ? vx < 0 : _horizontalSwipeDistance < 0;
                    _cycleFilterBySwipe(swipeLeft ? 1 : -1);
                  }
                  _isHorizontalSwipeGesture = false;
                  _notifyRenderManager();
                  return;
                }
                _notifyRenderManager();
                if (_isVerticalDragGesture) {
                  _isVerticalDragGesture = false;
                  if (_isTimelineMode) {
                    _handleCloseDragEnd(DragEndDetails(
                      velocity: details.velocity,
                      primaryVelocity: details.velocity.pixelsPerSecond.dy,
                    ));
                  } else {
                    _handleExternalVerticalDragEnd(DragEndDetails(
                      velocity: details.velocity,
                      primaryVelocity: details.velocity.pixelsPerSecond.dy,
                    ));
                  }
                }
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    key: _previewContainerKey,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Positioned.fill(
                          child: Container(color: Colors.black),
                        ),
                        // Main Video Clip Preview with Color Filters and Matrix transformations
                        Builder(
                          builder: (context) {
                            final activeClip = (_getActiveClipAt(_playheadTime)['clip'] as VideoClip?) ?? _currentPlayingVideoClip;
                            final double effScale = (activeClip != null && activeClip.scale != 1.0) ? activeClip.scale : _videoScale;
                            final double effRotation = (activeClip != null && activeClip.rotation != 0.0) ? activeClip.rotation : _videoRotation;
                            final Offset effOffset = (activeClip != null && activeClip.offset != Offset.zero) ? activeClip.offset : _videoOffset;
                            return ColorFiltered(
                              colorFilter: _effectiveColorFilter ??
                                  const ColorFilter.mode(Colors.transparent, BlendMode.dst),
                              child: (effScale != 1.0 || effRotation != 0.0 || effOffset != Offset.zero)
                                  ? Transform(
                                      alignment: Alignment.center,
                                      transform: Matrix4.identity()
                                        ..translate(effOffset.dx, effOffset.dy)
                                        ..rotateZ(effRotation)
                                        ..scale(effScale),
                                      child: SizedBox.expand(child: _buildMediaContent()),
                                    )
                                  : SizedBox.expand(child: _buildMediaContent()),
                            );
                          },
                        ),

                        if (_isTextEditingActive)
                          Positioned.fill(
                            child: Container(color: Colors.black.withOpacity(0.55)),
                          ),

                        if (_activeTransitionType != null && _transitionProgress > 0.0)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: _buildTransitionOverlayWidget(_activeTransitionType!, _transitionProgress),
                            ),
                          ),

                        // Draggable Text Overlays
                        Positioned.fill(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final double parentWidth = constraints.maxWidth;
                              final double parentHeight = constraints.maxHeight;
                              return Stack(
                                children: [
                                  for (final textClip in getActiveTextClips(_playheadTime))
                                    if (!_isTextEditingActive || _editingTextClip?.id != textClip.id)
                                      Positioned(
                                        left: textClip.position.dx * parentWidth,
                                        top: textClip.position.dy * parentHeight,
                                        child: GestureDetector(
                                          onScaleStart: (details) {
                                            _onInteractionStart(isOverlayDrag: true);
                                            _dragInitialPosition = textClip.position;
                                            _dragInitialScale = textClip.scale;
                                            _dragInitialRotation = textClip.rotation;
                                            _dragInitialFocalPoint = details.focalPoint;
                                            _selectedTextClipId = textClip.id;
                                          },
                                          onScaleUpdate: (details) {
                                            _onInteractionStart(isOverlayDrag: true);
                                            final bool hovering = _checkHoveringTrash(details.focalPoint);
                                            if (_isHoveringTrash != hovering) {
                                              setState(() {
                                                _isHoveringTrash = hovering;
                                              });
                                            }

                                            final double currentScale =
                                                (1.0 - (_slideController.value * 0.42)).clamp(0.1, 1.0);
                                            setState(() {
                                              final delta = (details.focalPoint - _dragInitialFocalPoint) / currentScale;
                                              textClip.position = Offset(
                                                (_dragInitialPosition.dx + (delta.dx / parentWidth))
                                                    .clamp(-0.2, 0.9),
                                                (_dragInitialPosition.dy + (delta.dy / parentHeight))
                                                    .clamp(-0.2, 0.9),
                                              );
                                              if (details.pointerCount > 1) {
                                                textClip.scale =
                                                    (_dragInitialScale * details.scale).clamp(0.4, 4.0);
                                                textClip.rotation = _dragInitialRotation + details.rotation;
                                              }
                                            });
                                          },
                                          onScaleEnd: (details) {
                                            if (_isHoveringTrash) {
                                              _pushUndoState();
                                              setState(() {
                                                _textClips.removeWhere((t) => t.id == textClip.id);
                                                if (_selectedTextClipId == textClip.id) {
                                                  _selectedTextClipId = null;
                                                }
                                              });
                                            }
                                            _onInteractionEnd();
                                          },
                                          onTap: () {
                                            _openTextDialog(clip: textClip);
                                          },
                                          child: Transform(
                                            alignment: Alignment.center,
                                            transform: Matrix4.identity()
                                              ..rotateZ(textClip.rotation)
                                              ..scale(textClip.scale),
                                            child: RepaintBoundary(
                                              key: _clipKeys.putIfAbsent(
                                                  'text_${textClip.id}', () => GlobalKey()),
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(
                                                    horizontal: 8, vertical: 4),
                                                decoration: textClip.hasBackground
                                                    ? BoxDecoration(
                                                        color: textClip.color == Colors.white ||
                                                                textClip.color == Colors.yellow
                                                            ? Colors.black.withOpacity(0.7)
                                                            : textClip.color,
                                                        borderRadius: BorderRadius.circular(6),
                                                      )
                                                    : null,
                                                child: AnimatedTextClip(
                                                  text: textClip.text,
                                                  animation: textClip.animation,
                                                  style: _getTextStyle(
                                                    textClip.fontFamily,
                                                    textClip.fontSize,
                                                    textClip.hasBackground
                                                        ? (textClip.color == Colors.white ||
                                                                textClip.color == Colors.yellow
                                                            ? Colors.black
                                                            : Colors.white)
                                                        : textClip.color,
                                                    effect: textClip.effect,
                                                  ),
                                                  textAlign: textClip.alignment,
                                                  styledRanges: textClip.styledRanges,
                                                  globalEffect: textClip.effect,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                ],
                              );
                            },
                          ),
                        ),

                        // Sticker overlays
                        for (int i = 0; i < _selectedStickers.length; i++)
                          Positioned(
                            left: _stickerPositions[i].dx,
                            top: _stickerPositions[i].dy,
                            child: GestureDetector(
                              onScaleStart: (details) {
                                _onInteractionStart(isOverlayDrag: true);
                                while (_stickerScales.length <= i) _stickerScales.add(1.0);
                                while (_stickerRotations.length <= i) _stickerRotations.add(0.0);
                                _gestureStartScale = _stickerScales[i];
                                _gestureStartRotation = _stickerRotations[i];
                              },
                              onScaleUpdate: (details) {
                                _onInteractionStart(isOverlayDrag: true);
                                final RenderBox? renderBox =
                                    _previewContainerKey.currentContext?.findRenderObject() as RenderBox?;
                                final double pW = renderBox?.size.width ?? 360.0;
                                final double pH = renderBox?.size.height ?? 640.0;

                                while (_stickerScales.length <= i) _stickerScales.add(1.0);
                                while (_stickerRotations.length <= i) _stickerRotations.add(0.0);

                                final bool hovering = _checkHoveringTrash(details.focalPoint);
                                if (_isHoveringTrash != hovering) {
                                  setState(() {
                                    _isHoveringTrash = hovering;
                                  });
                                }

                                final double currentScale =
                                    (1.0 - (_slideController.value * 0.42)).clamp(0.1, 1.0);
                                setState(() {
                                  double dx = _stickerPositions[i].dx +
                                      (details.focalPointDelta.dx / currentScale);
                                  double dy = _stickerPositions[i].dy +
                                      (details.focalPointDelta.dy / currentScale);
                                  _stickerPositions[i] =
                                      Offset(dx.clamp(0.0, pW - 40), dy.clamp(0.0, pH - 40));
                                  if (details.pointerCount > 1) {
                                    _stickerScales[i] =
                                        (_gestureStartScale * details.scale).clamp(0.4, 5.0);
                                    _stickerRotations[i] =
                                        _gestureStartRotation + details.rotation;
                                  }
                                });
                              },
                              onScaleEnd: (details) {
                                if (_isHoveringTrash) {
                                  setState(() {
                                    if (i < _selectedStickers.length) {
                                      _selectedStickers.removeAt(i);
                                      _stickerPositions.removeAt(i);
                                      if (i < _stickerScales.length) _stickerScales.removeAt(i);
                                      if (i < _stickerRotations.length) _stickerRotations.removeAt(i);
                                    }
                                  });
                                }
                                _onInteractionEnd();
                                _notifyRenderManager();
                              },
                              child: Transform(
                                alignment: Alignment.center,
                                transform: Matrix4.identity()
                                  ..rotateZ(i < _stickerRotations.length ? _stickerRotations[i] : 0.0)
                                  ..scale(i < _stickerScales.length ? _stickerScales[i] : 1.0),
                                child: RepaintBoundary(
                                  key: _clipKeys.putIfAbsent('sticker_$i', () => GlobalKey()),
                                  child: _isEmojiSticker(_selectedStickers[i])
                                      ? Text(_selectedStickers[i], style: const TextStyle(fontSize: 48))
                                      : _buildPhysicalSticker(_selectedStickers[i]),
                                ),
                              ),
                            ),
                          ),

                        // Top Navigation Bar (Only visible in landing / closed preview mode, smoothly fades on swipe)
                        if (!_isTextEditingActive && !_isTimelineMode && _slideController.value < 0.99)
                          Positioned(
                            top: 12,
                            left: 16,
                            right: 16,
                            child: AnimatedOpacity(
                              duration: const Duration(milliseconds: 200),
                              opacity: _isUserInteracting
                                  ? 0.0
                                  : ((1.0 - _slideController.value * 2.5) * (1.0 - _musicCurveAnimation.value * 2.5)).clamp(0.0, 1.0),
                              child: IgnorePointer(
                                ignoring: _isUserInteracting || _slideController.value > 0.05 || _musicCurveAnimation.value > 0.05,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    GestureDetector(
                                      onTap: _handleExit,
                                      child: Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: const BoxDecoration(
                                          color: Color(0xFF202126),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 24),
                                      ),
                                    ),
                                    GestureDetector(
                                      onTap: _openAudioDialog,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withOpacity(0.55),
                                          borderRadius: BorderRadius.circular(20),
                                          border: Border.all(color: Colors.white12),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            ClipRRect(
                                              borderRadius: BorderRadius.circular(4),
                                              child: _modalSongs.isNotEmpty &&
                                                      _modalSongs[0]['imageUrl'] != null
                                                  ? Image.network(
                                                      _modalSongs[0]['imageUrl'],
                                                      width: 24,
                                                      height: 24,
                                                      fit: BoxFit.cover,
                                                    )
                                                  : Container(
                                                      width: 24,
                                                      height: 24,
                                                      color: Colors.white10,
                                                      child: const Icon(Icons.music_note,
                                                          color: Colors.white70, size: 12),
                                                    ),
                                            ),
                                            const SizedBox(width: 8),
                                            const Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text('Explore audio',
                                                    style: TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 10,
                                                        fontWeight: FontWeight.bold)),
                                                Text('Tap to browse',
                                                    style:
                                                        TextStyle(color: Colors.white70, fontSize: 8)),
                                              ],
                                            ),
                                            const SizedBox(width: 6),
                                            const Icon(Icons.chevron_right_rounded,
                                                color: Colors.white70, size: 14),
                                          ],
                                        ),
                                      ),
                                    ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        GestureDetector(
                                          onTap: _canUndo ? _performUndo : null,
                                          child: Container(
                                            width: 38,
                                            height: 38,
                                            decoration: BoxDecoration(
                                              color: _canUndo
                                                  ? const Color(0xFF202126)
                                                  : Colors.black26,
                                              shape: BoxShape.circle,
                                            ),
                                            child: Icon(Icons.undo_rounded,
                                                color: _canUndo ? Colors.white : Colors.white24,
                                                size: 18),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        GestureDetector(
                                          onTap: _canRedo ? _performRedo : null,
                                          child: Container(
                                            width: 38,
                                            height: 38,
                                            decoration: BoxDecoration(
                                              color: _canRedo
                                                  ? const Color(0xFF202126)
                                                  : Colors.black26,
                                              shape: BoxShape.circle,
                                            ),
                                            child: Icon(Icons.redo_rounded,
                                                color: _canRedo ? Colors.white : Colors.white24,
                                                size: 18),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                        // Landing Mode Quick Tool Row
                        if (!_isTextEditingActive && !_isTimelineMode)
                          Positioned(
                            bottom: 20,
                            left: 0,
                            right: 0,
                            child: AnimatedOpacity(
                              duration: const Duration(milliseconds: 250),
                              opacity: _isUserInteracting
                                  ? 0.0
                                  : ((1.0 - _slideController.value * 2.0) * (1.0 - _musicCurveAnimation.value * 2.5)).clamp(0.0, 1.0),
                              child: IgnorePointer(
                                ignoring: _isUserInteracting || _slideController.value > 0.1 || _musicCurveAnimation.value > 0.05,
                                child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  padding: const EdgeInsets.symmetric(horizontal: 16),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                    children: widget.isVideo
                                        ? [
                                            _buildToolButton(Icons.music_note_rounded, 'Audio',
                                                onTap: _openAudioDialog),
                                            const SizedBox(width: 24),
                                            _buildToolButton(Icons.text_fields_rounded, 'Text',
                                                onTap: _openTextDialog),
                                            const SizedBox(width: 24),
                                            _buildToolButton(Icons.color_lens_outlined, 'Filter',
                                                onTap: _openFiltersDialog),
                                            const SizedBox(width: 24),
                                            _buildToolButton(
                                              _isVoiceRecording ? Icons.mic : Icons.mic_none_rounded,
                                              'Voice',
                                              color: _isVoiceRecording ? Colors.red : Colors.white,
                                              onTap: _toggleVoiceover,
                                            ),
                                            const SizedBox(width: 24),
                                            _buildToolButton(
                                              _captionsEnabled
                                                  ? Icons.closed_caption
                                                  : Icons.closed_caption_outlined,
                                              'Captions',
                                              color: _captionsEnabled ? Colors.green : Colors.white,
                                              onTap: () {
                                                setState(() {
                                                  _captionsEnabled = !_captionsEnabled;
                                                });
                                              },
                                            ),
                                            const SizedBox(width: 24),
                                            _buildToolButton(
                                                Icons.emoji_emotions_outlined, 'Stickers',
                                                onTap: _openStickersDialog),
                                          ]
                                        : [
                                            _buildToolButton(Icons.music_note_rounded, 'Audio',
                                                onTap: _openAudioDialog),
                                            const SizedBox(width: 24),
                                            _buildToolButton(Icons.text_fields_rounded, 'Text',
                                                onTap: _openTextDialog),
                                            const SizedBox(width: 24),
                                            _buildToolButton(Icons.color_lens_outlined, 'Filter',
                                                onTap: _openFiltersDialog),
                                            const SizedBox(width: 24),
                                            _buildToolButton(Icons.crop_rotate_rounded, 'Fit',
                                                onTap: () {
                                              _pushUndoState();
                                              setState(() {
                                                _isFitMode = !_isFitMode;
                                                for (final c in _videoClips) {
                                                  c.isFitMode = _isFitMode;
                                                }
                                              });
                                              _notifyRenderManager();
                                            }),
                                            const SizedBox(width: 24),
                                            _buildToolButton(
                                                Icons.emoji_emotions_outlined, 'Stickers',
                                                onTap: _openStickersDialog),
                                          ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                ],
              ),
            ),
          ),
        ),
      );
  }

  Widget _buildTrashBinOverlay() {
    return Positioned(
      bottom: 30,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: Center(
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: _isDraggingOverlay ? 1.0 : 0.0,
            child: AnimatedScale(
              duration: const Duration(milliseconds: 200),
              scale: _isHoveringTrash ? 1.15 : 1.0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  color: _isHoveringTrash ? Colors.red.shade700 : Colors.black.withOpacity(0.8),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(
                    color: _isHoveringTrash ? Colors.redAccent : Colors.white24,
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: _isHoveringTrash ? Colors.red.withOpacity(0.6) : Colors.black45,
                      blurRadius: 12,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _isHoveringTrash ? Icons.delete_forever_rounded : Icons.delete_outline_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _isHoveringTrash ? 'Release to delete' : 'Drag to delete',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: _isHoveringTrash ? FontWeight.bold : FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLandingBottomBar() {
    return Positioned(
      bottom: 20,
      left: 16,
      right: 16,
      child: SafeArea(
        child: AnimatedBuilder(
          animation: Listenable.merge([_slideController, _musicPickerController]),
          builder: (context, child) {
            final double animVal = _slideController.value;
            final double musicVal = _musicCurveAnimation.value;
            final double slideOpacity = (1.0 - animVal * 2.2).clamp(0.0, 1.0);
            final double musicOpacity = (1.0 - musicVal * 2.5).clamp(0.0, 1.0);
            final double combinedOpacity = slideOpacity * musicOpacity;

            return Transform.translate(
              offset: Offset(0, animVal * 50.0 + musicVal * 50.0),
              child: Opacity(
                opacity: _isUserInteracting ? 0.0 : combinedOpacity,
                child: IgnorePointer(
                  ignoring: _isUserInteracting || animVal > 0.1 || musicVal > 0.05,
                  child: child,
                ),
              ),
            );
          },
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onVerticalDragStart: _handleExternalVerticalDragStart,
            onVerticalDragUpdate: _handleExternalVerticalDragUpdate,
            onVerticalDragEnd: _handleExternalVerticalDragEnd,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GestureDetector(
                  onTap: () {
                    _slideController.forward().then((_) {
                      if (mounted) {
                        setState(() => _isTimelineMode = true);
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          _syncTimelineScrollPosition();
                        });
                      }
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1C1C1E),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: const Text(
                      'Edit video',
                      style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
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
        ),
      ),
    );
  }

  Widget _buildTimelineTopHeader(BuildContext context) {
    return Positioned(
      top: MediaQuery.of(context).padding.top + 10,
      left: 16,
      right: 16,
      child: AnimatedBuilder(
        animation: Listenable.merge([_slideController, _musicPickerController]),
        builder: (context, child) {
          final double animVal = _slideController.value;
          final double musicVal = _musicCurveAnimation.value;
          final double slideOpacity = (animVal > 0.4 ? (animVal - 0.4) / 0.6 : 0.0).clamp(0.0, 1.0);
          final double musicOpacity = (1.0 - musicVal * 2.5).clamp(0.0, 1.0);
          final double combinedOpacity = slideOpacity * musicOpacity;

          return Opacity(
            opacity: combinedOpacity,
            child: IgnorePointer(
              ignoring: animVal < 0.9 || musicVal > 0.05,
              child: child,
            ),
          );
        },
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          opacity: _isTransitionPanelOpen ? 0.0 : 1.0,
          child: IgnorePointer(
            ignoring: _isTransitionPanelOpen,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GestureDetector(
                  onTap: () {
                    _slideController.reverse().then((_) {
                      if (mounted) setState(() => _isTimelineMode = false);
                    });
                  },
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: Color(0xFF202126),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white, size: 28),
                  ),
                ),
                GestureDetector(
                  onTap: _finishEditing,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.arrow_forward_rounded, color: Colors.black, size: 24),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTimelineSlidingPanel(BuildContext context, double statusBarHeight, double safeAreaHeight) {
    final double screenHeight = MediaQuery.of(context).size.height;

    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      top: statusBarHeight + 20.0 + (safeAreaHeight - 100.0) * 0.58,
      child: AnimatedBuilder(
        animation: Listenable.merge([_slideController, _musicPickerController]),
        builder: (context, child) {
          final double animVal = _slideController.value;
          final double musicVal = _musicCurveAnimation.value;
          if (animVal <= 0.001) return const SizedBox.shrink();

          final double panelHeight =
              screenHeight - (statusBarHeight + 20.0 + (safeAreaHeight - 100.0) * 0.58);
          final double translateY = (1.0 - animVal) * panelHeight;
          final double opacity = animVal.clamp(0.0, 1.0) * (1.0 - musicVal * 2.5).clamp(0.0, 1.0);

          return Transform.translate(
            offset: Offset(0, translateY),
            child: Opacity(
              opacity: opacity,
              child: IgnorePointer(
                ignoring: animVal < 0.1 || musicVal > 0.05,
                child: child,
              ),
            ),
          );
        },
        child: LayoutBuilder(
                builder: (context, constraints) {
                  final double timelineHeight = constraints.maxHeight;
                  final double startPadding = (MediaQuery.of(context).size.width - 50) / 2;
                  final double animProgress = _transitionSplitController.value;
                  final bool inTransitionMode = _transitionSplitController.value > 0.01;

                  return SizedBox(
                    height: timelineHeight,
                    child: Column(
                      mainAxisSize: MainAxisSize.max,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Timeline Header Bar (Play/Pause, Counter, Undo/Redo) - swipe down to close!
                        GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onVerticalDragUpdate: _handleCloseDragUpdate,
                          onVerticalDragEnd: _handleCloseDragEnd,
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeInOut,
                            opacity: _isTransitionPanelOpen ? 0.0 : 1.0,
                            child: IgnorePointer(
                              ignoring: _isTransitionPanelOpen,
                              child: Container(
                                color: Colors.transparent,
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                child: Row(
                                  children: [
                                    GestureDetector(
                                      onTap: _togglePlayback,
                                      child: Icon(
                                        _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                        color: Colors.white,
                                        size: 28,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Text(
                                      '$_currentTime / $_totalTime',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const Spacer(),
                                    GestureDetector(
                                      onTap: _canUndo ? _performUndo : null,
                                      child: Icon(
                                        Icons.undo_rounded,
                                        color: _canUndo ? Colors.white : Colors.white24,
                                        size: 20,
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    GestureDetector(
                                      onTap: _canRedo ? _performRedo : null,
                                      child: Icon(
                                        Icons.redo_rounded,
                                        color: _canRedo ? Colors.white : Colors.white24,
                                        size: 20,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),

                        // Timeline multi-track tracks area
                        Expanded(
                          child: Stack(
                            children: [
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  if (_isVideoSelected ||
                                      _selectedTextClipId != null ||
                                      _selectedAudioClipId != null) {
                                    setState(() {
                                      _isVideoSelected = false;
                                      _selectedTextClipId = null;
                                      _selectedAudioClipId = null;
                                    });
                                  }
                                },
                                child: Opacity(
                                  opacity: inTransitionMode ? 0.0 : 1.0,
                                  child: IgnorePointer(
                                    ignoring: inTransitionMode,
                                    child: Padding(
                                      padding: const EdgeInsets.only(top: 8.0),
                                      child: Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          // Left Fixed Side Icons (Mute, Text, Audio)
                                          Container(
                                            width: 50,
                                            padding: const EdgeInsets.only(left: 6, right: 6, top: 20),
                                            color: Colors.black,
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.center,
                                              children: [
                                                GestureDetector(
                                                  onTap: () {
                                                    _pushUndoState();
                                                    setState(() {
                                                      _isMuted = !_isMuted;
                                                      _videoController?.setVolume(_isMuted ? 0.0 : 1.0);
                                                    });
                                                    _notifyRenderManager();
                                                  },
                                                  child: Container(
                                                    width: 38,
                                                    height: 72,
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFF202126),
                                                      borderRadius: BorderRadius.circular(8),
                                                    ),
                                                    child: Icon(
                                                      _isMuted
                                                          ? Icons.volume_off_rounded
                                                          : Icons.volume_up_rounded,
                                                      color: Colors.white,
                                                      size: 20,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                if (_textClips.isEmpty) ...[
                                                  Container(
                                                    height: 36,
                                                    alignment: Alignment.center,
                                                    child: GestureDetector(
                                                      onTap: () => _openTextDialog(),
                                                      child: Container(
                                                        width: 38,
                                                        height: 28,
                                                        decoration: BoxDecoration(
                                                          color: const Color(0xFF202126),
                                                          borderRadius: BorderRadius.circular(8),
                                                        ),
                                                        child: const Icon(Icons.title_rounded,
                                                            color: Colors.white, size: 16),
                                                      ),
                                                    ),
                                                  ),
                                                ] else ...[
                                                  for (int i = 0; i < _textClips.length; i++) ...[
                                                    Container(
                                                      height: 36,
                                                      alignment: Alignment.center,
                                                      child: GestureDetector(
                                                        onTap: () {
                                                          if (_isPlaying) _pausePlayback();
                                                          setState(() {
                                                            _selectedTextClipId = _textClips[i].id;
                                                            _selectedVideoClipId = null;
                                                            _selectedAudioClipId = null;
                                                            _isVideoSelected = false;
                                                          });
                                                        },
                                                        child: Container(
                                                          width: 38,
                                                          height: 28,
                                                          decoration: BoxDecoration(
                                                            color: _selectedTextClipId == _textClips[i].id
                                                                ? const Color(0xFFFFD60A)
                                                                : const Color(0xFF202126),
                                                            borderRadius: BorderRadius.circular(8),
                                                          ),
                                                          child: Icon(
                                                            Icons.title_rounded,
                                                            color: _selectedTextClipId == _textClips[i].id
                                                                ? Colors.black
                                                                : Colors.white,
                                                            size: 16,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                    if (i < _textClips.length - 1)
                                                      const SizedBox(height: 4),
                                                  ]
                                                ],
                                                if (_audioClips.isEmpty) ...[
                                                  Container(
                                                    height: 36,
                                                    alignment: Alignment.center,
                                                    child: GestureDetector(
                                                      onTap: _openAudioDialog,
                                                      child: Container(
                                                        width: 38,
                                                        height: 28,
                                                        decoration: BoxDecoration(
                                                          color: const Color(0xFF202126),
                                                          borderRadius: BorderRadius.circular(8),
                                                        ),
                                                        child: const Icon(Icons.music_note_rounded,
                                                            color: Colors.white, size: 16),
                                                      ),
                                                    ),
                                                  ),
                                                ] else ...[
                                                  for (int i = 0; i < _audioClips.length; i++) ...[
                                                    Container(
                                                      height: 36,
                                                      alignment: Alignment.center,
                                                      child: GestureDetector(
                                                        onTap: () {
                                                          if (_isPlaying) _pausePlayback();
                                                          setState(() {
                                                            _selectedAudioClipId = _audioClips[i].id;
                                                            _selectedVideoClipId = null;
                                                            _selectedTextClipId = null;
                                                            _isVideoSelected = false;
                                                          });
                                                        },
                                                        child: Container(
                                                          width: 38,
                                                          height: 28,
                                                          decoration: BoxDecoration(
                                                            color: _selectedAudioClipId ==
                                                                    _audioClips[i].id
                                                                ? const Color(0xFFFFD60A)
                                                                : const Color(0xFF202126),
                                                            borderRadius: BorderRadius.circular(8),
                                                          ),
                                                          child: Icon(
                                                            Icons.music_note_rounded,
                                                            color: _selectedAudioClipId ==
                                                                    _audioClips[i].id
                                                                ? Colors.black
                                                                : Colors.white,
                                                            size: 16,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                    if (i < _audioClips.length - 1)
                                                      const SizedBox(height: 4),
                                                  ]
                                                ]
                                              ],
                                            ),
                                          ),
                                          Expanded(
                                            child: LayoutBuilder(
                                              builder: (context, constraints) {
                                                final double viewportWidth = constraints.maxWidth;
                                                final double halfViewport = viewportWidth / 2;
                                                return Stack(
                                                  children: [
                                                    NotificationListener<ScrollNotification>(
                                                      onNotification: (ScrollNotification notification) {
                                                        if (notification is ScrollStartNotification) {
                                                          setState(() {
                                                            _isScrubbing = true;
                                                          });
                                                        } else if (notification is ScrollEndNotification) {
                                                          setState(() {
                                                            _isScrubbing = false;
                                                          });
                                                        }
                                                        return true;
                                                      },
                                                      child: SingleChildScrollView(
                                                        controller: _timelineScrollController,
                                                        scrollDirection: Axis.horizontal,
                                                        physics: _isDraggingTrimHandle
                                                            ? const NeverScrollableScrollPhysics()
                                                            : const ClampingScrollPhysics(),
                                                        padding: EdgeInsets.only(
                                                          left: (halfViewport - 18.0)
                                                              .clamp(0.0, double.infinity),
                                                          right: halfViewport,
                                                        ),
                                                        child: Column(
                                                          crossAxisAlignment: CrossAxisAlignment.start,
                                                          children: [
                                                            _buildTimelineRuler(),
                                                            const SizedBox(height: 4),
                                                            _buildVideoTrackRow(),
                                                            const SizedBox(height: 4),
                                                            if (_textClips.isEmpty)
                                                              _buildAddTextPlaceholder()
                                                            else
                                                              ..._textClips.asMap().entries.map(
                                                                  (e) => _buildTextTrackLayer(
                                                                      e.value, e.key)),
                                                            const SizedBox(height: 4),
                                                            if (_audioClips.isEmpty)
                                                              _buildAddAudioPlaceholder()
                                                            else
                                                              ..._audioClips.asMap().entries.map(
                                                                  (e) => _buildAudioTrackLayer(
                                                                      e.value, e.key)),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                    Positioned(
                                                      left: halfViewport - 1.0,
                                                      top: 0,
                                                      bottom: 0,
                                                      child: Container(width: 2, color: Colors.white),
                                                    ),
                                                  ],
                                                );
                                              },
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              if (inTransitionMode || _isTransitionPanelOpen)
                                Positioned.fill(
                                  child: _buildSplitTransitionOverlay(animProgress),
                                ),
                            ],
                          ),
                        ),

                        // Bottom Toolbar / Context Tools or Transition Apply/Done buttons
                        Container(
                          color: Colors.black,
                          padding: EdgeInsets.only(
                            left: 16,
                            right: 16,
                            bottom: 8 + MediaQuery.of(context).padding.bottom,
                            top: 4,
                          ),
                          child: SizedBox(
                            height: 56,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Positioned.fill(
                                  child: Opacity(
                                    opacity: (1.0 - animProgress).clamp(0.0, 1.0),
                                    child: IgnorePointer(
                                      ignoring: inTransitionMode,
                                      child: SingleChildScrollView(
                                        scrollDirection: Axis.horizontal,
                                        child: Row(
                                          children: _buildTimelineContextTools()
                                              .map((w) => Padding(
                                                    padding:
                                                        const EdgeInsets.symmetric(horizontal: 3.5),
                                                    child: w,
                                                  ))
                                              .toList(),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned.fill(
                                  child: Opacity(
                                    opacity: animProgress.clamp(0.0, 1.0),
                                    child: IgnorePointer(
                                      ignoring: !inTransitionMode,
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          GestureDetector(
                                            onTap: _applyTransitionToAllClips,
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(
                                                  horizontal: 20, vertical: 12),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF262626),
                                                borderRadius: BorderRadius.circular(22),
                                              ),
                                              child: const Text(
                                                'Apply to all',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ),
                                          GestureDetector(
                                            onTap: () => _closeTransitionPanel(isConfirmed: true),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(
                                                  horizontal: 24, vertical: 12),
                                              decoration: BoxDecoration(
                                                color: Colors.white,
                                                borderRadius: BorderRadius.circular(22),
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
                                        ],
                                      ),
                                    ),
                                  ),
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
            ),
    );
  }

  void _handleScreenPop(bool didPop) {
    if (didPop) return;
    if (_isTransitionPanelOpen) {
      _closeTransitionPanel(isConfirmed: false);
      return;
    } else if (_isTextEditingActive) {
      _textFocusNode.requestFocus();
      return;
    } else if (_isAudioTrimmerOpen) {
      _catalogPlayer?.pause();
      setState(() {
        _isAudioTrimmerOpen = false;
      });
      _openMusicPickerSheet(context);
      return;
    } else if (_isMusicOpen || _musicPickerController.value > 0) {
      _closeMusicPicker();
      return;
    } else if (_isTimelineMode) {
      if (_isVideoSelected || _selectedTextClipId != null || _selectedAudioClipId != null) {
        setState(() {
          _isVideoSelected = false;
          _selectedTextClipId = null;
          _selectedAudioClipId = null;
        });
      } else {
        _slideController.reverse().then((_) {
          if (mounted) {
            setState(() {
              _isTimelineMode = false;
              _isVideoSelected = false;
            });
          }
        });
      }
    } else {
      _handleExit();
    }
  }
}
