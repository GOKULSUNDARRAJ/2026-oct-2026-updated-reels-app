part of '../../edit_reel_screen.dart';

extension EditReelTransitionsPart on _EditReelScreenState {
  void _updateTransitionProgressForPlayhead(Duration time) {
    if (_videoClips.isEmpty) {
      _activeTransitionType = null;
      _transitionProgress = 0.0;
      return;
    }
    final active = _getActiveClipAt(time);
    final VideoClip? clip = active['clip'];
    final Duration clipStart = active['clipStart'];
    if (clip == null) {
      _activeTransitionType = null;
      _transitionProgress = 0.0;
      return;
    }
    final activeIndex = _videoClips.indexOf(clip);
    if (activeIndex != -1 && activeIndex < _videoClips.length - 1) {
      final nextClip = _videoClips[activeIndex + 1];
      final double elapsedInClipMs = (time - clipStart).inMilliseconds.toDouble();
      final double msRemaining = clip.timelineDuration.inMilliseconds - elapsedInClipMs;

      final bool isControllerAlreadyReadyForNext = nextClip.isVideo &&
          _isControllerForClip(_videoController, nextClip) &&
          _videoController!.value.isInitialized;

      if (nextClip.isVideo && !isControllerAlreadyReadyForNext && msRemaining <= 1500 && msRemaining > 0) {
        _preloadNextVideoClip(nextClip);
      }

      // Warm-start the upcoming video decoder 140ms before the cut point so it is already decoding frames at 0ms
      if (_isPlaying && nextClip.isVideo && msRemaining <= 140 && msRemaining > 0) {
        if (_preloadedVideoController != null &&
            _preloadedVideoClipId == nextClip.id &&
            _preloadedVideoController!.value.isInitialized &&
            !_preloadedVideoController!.value.isPlaying) {
          _preloadedVideoController!.play().catchError((_) {});
        } else if (!clip.isVideo &&
            isControllerAlreadyReadyForNext &&
            !_videoController!.value.isPlaying) {
          _videoController!.play().catchError((_) {});
        }
      }

      if (nextClip.transition != null && nextClip.transition!.type != TransitionType.none) {
        final double maxAllowed = math.min(
          clip.timelineDuration.inMilliseconds / 1000.0,
          nextClip.timelineDuration.inMilliseconds / 1000.0,
        ) * 0.8;
        final double effectiveDurSec = (nextClip.transition!.durationSec).clamp(0.1, math.max(0.1, maxAllowed));
        final double transDurMs = effectiveDurSec * 1000.0;
        if (msRemaining <= transDurMs && msRemaining > 0) {
          _activeTransitionType = nextClip.transition!.type;
          _transitionProgress = (1.0 - (msRemaining / transDurMs)).clamp(0.0, 1.0);
          return;
        } else if (msRemaining <= 0 && msRemaining >= -120) {
          _activeTransitionType = nextClip.transition!.type;
          _transitionProgress = 1.0;
          return;
        }
      }
    }
    _activeTransitionType = null;
    _transitionProgress = 0.0;
  }

  void _openTransitionPanel(int clipIndex) {
    if (clipIndex <= 0 || clipIndex >= _videoClips.length) return;

    final clip = _videoClips[clipIndex];
    final prevClip = _videoClips[clipIndex - 1];
    final double maxAllowed = math.min(
      prevClip.timelineDuration.inMilliseconds / 1000.0,
      clip.timelineDuration.inMilliseconds / 1000.0,
    ) * 0.8;
    final double maxDur = math.max(0.2, math.min(2.0, maxAllowed));

    _activeTransitionClipIndex = clipIndex;
    _currentSelectedTransitionType = clip.transition?.type ?? TransitionType.none;
    _currentSelectedTransitionDuration = (clip.transition?.durationSec ?? 0.5).clamp(0.1, maxDur);
    _initialTransitionBeforeEdit = clip.transition != null
        ? TransitionInfo(type: clip.transition!.type, durationSec: clip.transition!.durationSec)
        : null;

    _selectedVideoClipId = null;
    _selectedAudioClipId = null;
    _selectedTextClipId = null;
    _isVideoSelected = false;

    int activeIndex = 0;
    if (_currentSelectedTransitionType != TransitionType.none) {
      activeIndex = kAvailableTransitions.indexWhere((m) => m.type == _currentSelectedTransitionType) + 1;
      if (activeIndex < 0) activeIndex = 0;
    }
    _transitionActivePageIndex = activeIndex;
    _transitionPageController?.dispose();
    _transitionPageController = null;

    setState(() {
      _isTransitionPanelOpen = true;
    });
    _transitionSplitController.forward(from: 0.0);

    Duration cutTime = Duration.zero;
    for (int i = 0; i < clipIndex; i++) {
      cutTime += _videoClips[i].timelineDuration;
    }
    final loopStart = cutTime - const Duration(milliseconds: 1200) < Duration.zero
        ? Duration.zero
        : cutTime - const Duration(milliseconds: 1200);
    final loopEnd = cutTime + const Duration(milliseconds: 1200);

    _seekTimeline(loopStart, syncScroll: false);
    if (!_isPlaying) {
      _togglePlayback();
    }

    _transitionPreviewLoopTimer?.cancel();
    _transitionPreviewLoopTimer = Timer.periodic(const Duration(milliseconds: 35), (_) {
      if (!mounted || !_isTransitionPanelOpen) return;
      if (_playheadTime >= loopEnd || _playheadTime < loopStart) {
        _seekTimeline(loopStart, syncScroll: false);
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollTransitionCarouselToActive();
    });
  }

  void _selectTransitionEffect(TransitionType type) {
    if (_activeTransitionClipIndex <= 0 || _activeTransitionClipIndex >= _videoClips.length) return;
    final clip = _videoClips[_activeTransitionClipIndex];

    setState(() {
      _currentSelectedTransitionType = type;
      if (type == TransitionType.none) {
        clip.transition = null;
      } else {
        clip.transition = TransitionInfo(
          type: type,
          durationSec: _currentSelectedTransitionDuration,
        );
      }
    });

    Duration cutTime = Duration.zero;
    for (int i = 0; i < _activeTransitionClipIndex; i++) {
      cutTime += _videoClips[i].timelineDuration;
    }
    final loopStart = cutTime - const Duration(milliseconds: 1200) < Duration.zero
        ? Duration.zero
        : cutTime - const Duration(milliseconds: 1200);
    _seekTimeline(loopStart, syncScroll: false);
    if (!_isPlaying) {
      _togglePlayback();
    }
    _scrollTransitionCarouselToActive();
  }

  void _updateTransitionDuration(double duration) {
    if (_activeTransitionClipIndex <= 0 || _activeTransitionClipIndex >= _videoClips.length) return;
    setState(() {
      _currentSelectedTransitionDuration = duration;
      if (_videoClips[_activeTransitionClipIndex].transition != null) {
        _videoClips[_activeTransitionClipIndex].transition!.durationSec = duration;
      }
    });
  }

  void _applyTransitionToAllClips() {
    if (_videoClips.length <= 1) return;
    _pushUndoState();
    setState(() {
      for (int i = 1; i < _videoClips.length; i++) {
        if (_currentSelectedTransitionType == TransitionType.none) {
          _videoClips[i].transition = null;
        } else {
          final double maxAllowed = math.min(
            _videoClips[i - 1].timelineDuration.inMilliseconds / 1000.0,
            _videoClips[i].timelineDuration.inMilliseconds / 1000.0,
          ) * 0.8;
          final double dur = math.min(_currentSelectedTransitionDuration, maxAllowed);
          _videoClips[i].transition = TransitionInfo(
            type: _currentSelectedTransitionType,
            durationSec: dur,
          );
        }
      }
    });
    _notifyRenderManager();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Applied ${_currentSelectedTransitionType.name.toUpperCase()} to all transitions'),
        backgroundColor: const Color(0xFF2C2C2E),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _closeTransitionPanel({required bool isConfirmed}) {
    _transitionPreviewLoopTimer?.cancel();
    _transitionPreviewLoopTimer = null;
    _transitionPageController?.dispose();
    _transitionPageController = null;

    if (!isConfirmed && _activeTransitionClipIndex > 0 && _activeTransitionClipIndex < _videoClips.length) {
      _videoClips[_activeTransitionClipIndex].transition = _initialTransitionBeforeEdit;
      _activeTransitionType = null;
      _transitionProgress = 0.0;
    } else if (isConfirmed) {
      _pushUndoState();
      _notifyRenderManager();
    }

    if (_isPlaying) {
      _pausePlayback();
    }

    _transitionSplitController.reverse().then((_) {
      if (mounted) {
        setState(() {
          _isTransitionPanelOpen = false;
          _activeTransitionClipIndex = -1;
          _activeTransitionType = null;
          _transitionProgress = 0.0;
          _selectedVideoClipId = null;
          _selectedAudioClipId = null;
          _selectedTextClipId = null;
          _isVideoSelected = false;
        });
      }
    });
  }

  void _scrollTransitionCarouselToActive() {
    if (_transitionPageController == null || !_transitionPageController!.hasClients) return;
    int index = 0;
    if (_currentSelectedTransitionType != TransitionType.none) {
      index = kAvailableTransitions.indexWhere((m) => m.type == _currentSelectedTransitionType) + 1;
    }
    if (index < 0) index = 0;
    _transitionActivePageIndex = index;
    if (_transitionPageController!.hasClients) {
      _transitionPageController!.animateToPage(
        index,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Widget _buildSplitTransitionOverlay(double animProgress) {
    if (_activeTransitionClipIndex <= 0 || _activeTransitionClipIndex >= _videoClips.length) {
      return const SizedBox.shrink();
    }
    final clip = _videoClips[_activeTransitionClipIndex];
    final prevClip = _videoClips[_activeTransitionClipIndex - 1];

    return LayoutBuilder(
      builder: (context, constraints) {
        final double screenWidth = constraints.maxWidth;
        const double cardWidth = 40.0;
        const double cardHeight = 104.0;
        const double itemSlotWidth = 72.0;
        final double halfScreen = screenWidth / 2;

        // Clip 1 moves smoothly from center cut point to left edge (left: 0.0)
        final double leftCardX = (halfScreen - cardWidth) * (1.0 - animProgress);
        // Clip 2 moves smoothly from center cut point to right edge (right: 0.0)
        final double rightCardOffset = (halfScreen - cardWidth) * (1.0 - animProgress);

        const double trackTop = 10.0;
        final double targetViewportFraction = itemSlotWidth / screenWidth;

        if (_transitionPageController == null ||
            (_transitionPageController!.viewportFraction - targetViewportFraction).abs() > 0.001) {
          _transitionPageController?.dispose();
          _transitionPageController = PageController(
            initialPage: _transitionActivePageIndex,
            viewportFraction: targetViewportFraction,
          );
        }

        return Container(
          color: Colors.black,
          child: AnimatedBuilder(
            animation: _transitionPageController!,
            builder: (context, _) {
              final double currentPage = (_transitionPageController!.hasClients &&
                      _transitionPageController!.page != null)
                  ? _transitionPageController!.page!
                  : _transitionActivePageIndex.toDouble();

              final int closestIndex = currentPage.round().clamp(0, kAvailableTransitions.length);
              final String selectedTitle = closestIndex == 0
                  ? 'Choose transition'
                  : kAvailableTransitions[closestIndex - 1].name;

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // 1. Horizontal Snapping Carousel of Circular Transition Icons
                  Positioned(
                    top: trackTop,
                    left: 0,
                    right: 0,
                    height: cardHeight,
                    child: Opacity(
                      opacity: animProgress.clamp(0.0, 1.0),
                      child: Transform.scale(
                        scale: (0.85 + 0.15 * animProgress).clamp(0.0, 1.0),
                        child: PageView.builder(
                          controller: _transitionPageController,
                          clipBehavior: Clip.none,
                          physics: animProgress > 0.6
                              ? const BouncingScrollPhysics()
                              : const NeverScrollableScrollPhysics(),
                          itemCount: kAvailableTransitions.length + 1,
                          onPageChanged: (pageIndex) {
                            _transitionActivePageIndex = pageIndex;
                            final TransitionType newType = pageIndex == 0
                                ? TransitionType.none
                                : kAvailableTransitions[pageIndex - 1].type;
                            if (_currentSelectedTransitionType != newType) {
                              _selectTransitionEffect(newType);
                            }
                          },
                          itemBuilder: (context, index) {
                            final bool isNone = index == 0;
                            final TransitionEffectMeta? meta =
                                isNone ? null : kAvailableTransitions[index - 1];
                            final TransitionType itemType =
                                isNone ? TransitionType.none : meta!.type;

                            final double dist = (currentPage - index).abs();
                            final double itemDiameter;
                            final double itemOpacity;

                            if (dist <= 1.0) {
                              itemDiameter = 72.0 - (72.0 - 52.0) * dist;
                              itemOpacity = 1.0;
                            } else if (dist <= 2.0) {
                              itemDiameter = 52.0 - (52.0 - 38.0) * (dist - 1.0);
                              itemOpacity = 1.0 - 0.25 * (dist - 1.0);
                            } else {
                              final double beyond = (dist - 2.0).clamp(0.0, 1.0);
                              itemDiameter = 38.0 - (38.0 - 24.0) * beyond;
                              itemOpacity = (0.75 - 0.5 * beyond).clamp(0.2, 0.75);
                            }

                            return Center(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: animProgress > 0.6
                                    ? () {
                                        _transitionActivePageIndex = index;
                                        _transitionPageController?.animateToPage(
                                          index,
                                          duration: const Duration(milliseconds: 250),
                                          curve: Curves.easeOutCubic,
                                        );
                                        _selectTransitionEffect(itemType);
                                      }
                                    : null,
                                child: _buildInstagramTransitionItem(
                                  meta: meta,
                                  isNone: isNone,
                                  diameter: itemDiameter,
                                  opacity: itemOpacity,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),

                  // 2. Fixed Center Reticle (White Selection Ring pinned in center)
                  Positioned(
                    top: trackTop + (cardHeight - 80.0) / 2,
                    left: (screenWidth - 80.0) / 2,
                    width: 80.0,
                    height: 80.0,
                    child: Opacity(
                      opacity: animProgress.clamp(0.0, 1.0),
                      child: IgnorePointer(
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3.5),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // 3. Left Peek Card & Solid black backdrop to hide scrolling items cleanly
                  Positioned(
                    left: 0,
                    top: trackTop,
                    width: cardWidth,
                    height: cardHeight,
                    child: const ColoredBox(color: Colors.black),
                  ),
                  Positioned(
                    left: leftCardX,
                    top: trackTop,
                    width: cardWidth,
                    height: cardHeight,
                    child: IgnorePointer(
                      child: _buildClipPeekCard(prevClip, isLeft: true, width: cardWidth, height: cardHeight),
                    ),
                  ),

                  // 4. Right Peek Card & Solid black backdrop to hide scrolling items cleanly
                  Positioned(
                    right: 0,
                    top: trackTop,
                    width: cardWidth,
                    height: cardHeight,
                    child: const ColoredBox(color: Colors.black),
                  ),
                  Positioned(
                    right: rightCardOffset,
                    top: trackTop,
                    width: cardWidth,
                    height: cardHeight,
                    child: IgnorePointer(
                      child: _buildClipPeekCard(clip, isLeft: false, width: cardWidth, height: cardHeight),
                    ),
                  ),

                  // 5. Active Transition Name below carousel
                  Positioned(
                    top: trackTop + cardHeight + 10.0,
                    left: 0,
                    right: 0,
                    child: Opacity(
                      opacity: animProgress.clamp(0.0, 1.0),
                      child: Center(
                        child: Text(
                          selectedTitle,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildInstagramTransitionItem({
    required TransitionEffectMeta? meta,
    required bool isNone,
    required double diameter,
    required double opacity,
  }) {
    Widget innerGraphic;

    if (isNone) {
      innerGraphic = Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF1E1E22),
          border: Border.all(color: Colors.white38, width: 1.5),
        ),
        child: Center(
          child: Icon(
            Icons.close_rounded,
            color: Colors.white,
            size: (diameter * 0.44).clamp(14.0, 32.0),
          ),
        ),
      );
    } else {
      switch (meta!.type) {
        case TransitionType.zoom:
          innerGraphic = Container(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [Color(0xFF00E5FF), Color(0xFF2979FF), Color(0xFF7C4DFF), Color(0xFF180B38)],
                stops: [0.0, 0.35, 0.75, 1.0],
              ),
            ),
            child: const CustomPaint(
              painter: ZoomRingsPainter(),
            ),
          );
          break;
        case TransitionType.blur:
          innerGraphic = Container(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  Colors.white,
                  Color(0xFF80D8FF),
                  Color(0xFF7C4DFF),
                  Color(0xFF180B38),
                ],
                stops: [0.0, 0.28, 0.70, 1.0],
              ),
            ),
          );
          break;
        case TransitionType.warp:
          innerGraphic = Container(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF8A2387), Color(0xFFE94057), Color(0xFF2575FC)],
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                const CustomPaint(painter: WarpStreaksPainter()),
                Center(
                  child: Icon(
                    Icons.arrow_forward_rounded,
                    color: Colors.white,
                    size: (diameter * 0.38).clamp(12.0, 28.0),
                  ),
                ),
              ],
            ),
          );
          break;
        case TransitionType.flash: // Flare
          innerGraphic = Container(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  Color(0xFF80D8FF),
                  Color(0xFF7C4DFF),
                  Color(0xFF180B38),
                ],
                stops: [0.0, 0.60, 1.0],
              ),
            ),
            child: const CustomPaint(
              painter: FlareStarPainter(),
            ),
          );
          break;
        case TransitionType.spin:
          innerGraphic = Container(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: SweepGradient(
                colors: [
                  Color(0xFF37ECBA),
                  Color(0xFF72AFD3),
                  Color(0xFF8A2387),
                  Color(0xFF37ECBA),
                ],
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                const CustomPaint(painter: SpinVortexPainter()),
                Center(
                  child: Icon(
                    Icons.sync_rounded,
                    color: Colors.white,
                    size: (diameter * 0.42).clamp(12.0, 26.0),
                  ),
                ),
              ],
            ),
          );
          break;
        case TransitionType.glitch:
          innerGraphic = Container(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF1A0B2E), Color(0xFF0F2027)],
              ),
            ),
            child: const CustomPaint(painter: GlitchIconPainter()),
          );
          break;
        case TransitionType.dissolve:
          innerGraphic = Container(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFFA709A), Color(0xFFFEE140)],
              ),
            ),
            child: Center(
              child: Icon(
                Icons.auto_awesome_rounded,
                color: Colors.white,
                size: (diameter * 0.40).clamp(12.0, 24.0),
              ),
            ),
          );
          break;
        case TransitionType.fade:
          innerGraphic = Container(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF666666), Color(0xFF222222)],
              ),
            ),
            child: Center(
              child: Icon(
                Icons.opacity_rounded,
                color: Colors.white,
                size: (diameter * 0.40).clamp(12.0, 24.0),
              ),
            ),
          );
          break;
        case TransitionType.slide:
          innerGraphic = Container(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF11998E), Color(0xFF38EF7D)],
              ),
            ),
            child: Center(
              child: Icon(
                Icons.swap_horiz_rounded,
                color: Colors.white,
                size: (diameter * 0.42).clamp(12.0, 26.0),
              ),
            ),
          );
          break;
        case TransitionType.wipe:
          innerGraphic = Container(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFFC466B), Color(0xFF3F5EFB)],
              ),
            ),
            child: Center(
              child: Icon(
                Icons.cleaning_services_rounded,
                color: Colors.white,
                size: (diameter * 0.40).clamp(12.0, 24.0),
              ),
            ),
          );
          break;
        default:
          innerGraphic = Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: meta.gradientColors,
              ),
            ),
            child: Center(
              child: Icon(
                meta.icon,
                color: Colors.white,
                size: (diameter * 0.40).clamp(12.0, 24.0),
              ),
            ),
          );
      }
    }

    return Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: SizedBox(
        width: diameter,
        height: diameter,
        child: innerGraphic,
      ),
    );
  }

  Widget _buildClipPeekCard(VideoClip clip, {required bool isLeft, double width = 36.0, double height = 104.0}) {
    Widget imageContent;
    if (clip.thumbnailBytes != null && clip.thumbnailBytes!.isNotEmpty) {
      imageContent = Image.memory(
        clip.thumbnailBytes!,
        fit: BoxFit.cover,
        width: width,
        height: height,
      );
    } else if (clip.mediaPath != null && File(clip.mediaPath!).existsSync()) {
      imageContent = Image.file(
        File(clip.mediaPath!),
        fit: BoxFit.cover,
        width: width,
        height: height,
        errorBuilder: (_, __, ___) => Container(
          width: width,
          height: height,
          color: const Color(0xFF262629),
          child: const Icon(Icons.videocam_rounded, color: Colors.white38, size: 20),
        ),
      );
    } else {
      imageContent = Container(
        width: width,
        height: height,
        color: const Color(0xFF262629),
        child: const Icon(Icons.videocam_rounded, color: Colors.white38, size: 20),
      );
    }

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E22),
        borderRadius: BorderRadius.only(
          topLeft: isLeft ? Radius.zero : const Radius.circular(8),
          bottomLeft: isLeft ? Radius.zero : const Radius.circular(8),
          topRight: isLeft ? const Radius.circular(8) : Radius.zero,
          bottomRight: isLeft ? const Radius.circular(8) : Radius.zero,
        ),
        border: Border(
          top: const BorderSide(color: Colors.white24, width: 1.0),
          bottom: const BorderSide(color: Colors.white24, width: 1.0),
          left: isLeft ? BorderSide.none : const BorderSide(color: Colors.white24, width: 1.0),
          right: isLeft ? const BorderSide(color: Colors.white24, width: 1.0) : BorderSide.none,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.55),
            blurRadius: 6,
            offset: Offset(isLeft ? 2 : -2, 0),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: imageContent,
    );
  }
}
