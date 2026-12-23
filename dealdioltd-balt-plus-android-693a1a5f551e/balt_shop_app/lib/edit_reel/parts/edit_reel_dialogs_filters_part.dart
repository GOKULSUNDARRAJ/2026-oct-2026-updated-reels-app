part of '../../edit_reel_screen.dart';

extension EditReelDialogsFiltersPart on _EditReelScreenState {
  void _cycleFilterBySwipe(int direction) {
    if (_filters.isEmpty) return;
    VideoClip? selectedClip;
    if (_selectedVideoClipId != null) {
      final idx = _videoClips.indexWhere((c) => c.id == _selectedVideoClipId);
      if (idx != -1) selectedClip = _videoClips[idx];
    } else if (_currentPlayingVideoClip != null) {
      selectedClip = _currentPlayingVideoClip;
    }
    final String activeName = (selectedClip?.filterName ?? _selectedFilterName) ?? 'Normal';
    int currentIndex = _filters.indexWhere((f) => f['name'] == activeName);
    if (currentIndex == -1) currentIndex = 0;

    final int nextIndex = (currentIndex + direction + _filters.length) % _filters.length;
    _applyFilterAtIndex(nextIndex);
  }

  void _applyFilterAtIndex(int index) {
    if (index < 0 || index >= _filters.length) return;
    final f = _filters[index];
    final String name = f['name'] as String;
    final ColorFilter? filter = f['filter'] as ColorFilter?;

    HapticFeedback.selectionClick();
    _pushUndoState();
    _swipeFilterIndicatorTimer?.cancel();

    setState(() {
      _selectedFilterName = name;
      _activeColorFilter = filter;
      _showSwipeFilterIndicator = true;

      if (_selectedVideoClipId != null && _isTimelineMode) {
        final idx = _videoClips.indexWhere((c) => c.id == _selectedVideoClipId);
        if (idx != -1) {
          _videoClips[idx].filterName = name;
          _videoClips[idx].colorFilter = filter;
        }
      } else {
        for (final c in _videoClips) {
          c.filterName = name;
          c.colorFilter = filter;
        }
        if (_currentPlayingVideoClip != null) {
          _currentPlayingVideoClip!.filterName = name;
          _currentPlayingVideoClip!.colorFilter = filter;
        }
      }
    });

    _swipeFilterIndicatorTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) {
        setState(() {
          _showSwipeFilterIndicator = false;
        });
      }
    });
    _notifyRenderManager();
  }

  void _openFiltersDialog() {
    VideoClip? selectedClip;
    if (_selectedVideoClipId != null) {
      final idx = _videoClips.indexWhere((c) => c.id == _selectedVideoClipId);
      if (idx != -1) selectedClip = _videoClips[idx];
    }
    final activeName = selectedClip != null ? selectedClip.filterName : _selectedFilterName;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Select Filter',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 100,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _filters.length,
                itemBuilder: (context, index) {
                  final f = _filters[index];
                  final isSelected = activeName == f['name'] || (activeName == null && f['name'] == 'Normal');
                  return GestureDetector(
                    onTap: () {
                      _pushUndoState();
                      setState(() {
                        if (selectedClip != null) {
                          selectedClip.filterName = f['name'];
                          selectedClip.colorFilter = f['filter'];
                        } else {
                          _selectedFilterName = f['name'];
                          _activeColorFilter = f['filter'];
                          if (_videoClips.isNotEmpty) {
                            _videoClips.first.filterName = f['name'];
                            _videoClips.first.colorFilter = f['filter'];
                          }
                        }
                      });
                      _notifyRenderManager();
                      Navigator.pop(context);
                    },
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 8),
                      width: 80,
                      decoration: BoxDecoration(
                        color: isSelected ? Colors.white12 : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: isSelected ? Colors.white : Colors.white10),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.filter_vintage_outlined, color: isSelected ? Colors.white : Colors.white60),
                          const SizedBox(height: 6),
                          Text(f['name'], style: TextStyle(color: isSelected ? Colors.white : Colors.white60, fontSize: 12)),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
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
    } else if (upper.contains("Â£") || upper.contains("\$") || upper.contains("FOR Â£") || upper.contains("FOR \$") || upper.contains("FROM ")) {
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

  bool _isEmojiSticker(String sticker) {
    final List<String> emojis = ['ðŸ”¥', 'âœ¨', 'ðŸ˜‚', 'ðŸ‘‘', 'ðŸ˜Ž', 'ðŸŽ‰', 'ðŸŒŸ', 'ðŸ’–', 'ðŸŽ¬', 'â˜•'];
    return emojis.contains(sticker);
  }

  void _openStickersDialog() {
    final Map<String, List<String>> stickerCategories = {
      'Emojis': ['ðŸ”¥', 'âœ¨', 'ðŸ˜‚', 'ðŸ‘‘', 'ðŸ˜Ž', 'ðŸŽ‰', 'ðŸŒŸ', 'ðŸ’–', 'ðŸŽ¬', 'â˜•'],
      'Buy X Get Y': [
        'Buy 1 Get 1 Free',
        'Buy 1 Get 2 Free',
        'Buy 2 Get 1 Free',
        'Buy 2 Get 2 Free',
        'Buy 3 Get 1 Free',
        'Buy 4 Get 2 Free',
        'Buy Any 2, Get 1 at 50% Off',
      ],
      'Combos': [
        'Meal Deal â€“ Burger + Fries + Drink',
        'Family Feast (Serves 4)',
        'Friends Combo (Serves 2)',
        'Party Pack',
        'Chicken Bucket Deal',
        'Pizza & Wings Combo',
        'Wrap Meal Deal',
        'Kids Meal Deal',
      ],
      'Discounts': [
        '10% Off',
        '15% Off',
        '20% Off',
        '25% Off',
        '30% Off',
        '40% Off',
        'Flat 50% Off on Selected Items',
        'Happy Hour 3 PM â€“ 6 PM',
        'Buy 1 Drink, Get 1 Free',
        '20% Off During Happy Hours',
      ],
      'Fixed Price': [
        'Any Pizza for Â£9.99',
        'Any 2 Burgers for Â£12.99',
        'Lunch from Â£5.99',
        'Family Meal for Â£24.99',
        'Mix & Match â€“ Any 3 Items for Â£15',
      ],
      'Free Items': [
        'Free Fries with Any Burger',
        'Free Garlic Bread with Pizza',
        'Free Soft Drink with Wrap',
        'Free Dessert on Orders Over Â£25',
        'Free Dipping Sauce',
      ],
      'Spend Offers': [
        'Spend Â£20 â€“ Get Free Fries',
        'Spend Â£30 â€“ Get Free Pizza',
        'Spend Â£40 â€“ Get 10% Off',
        'Spend Â£50 â€“ Free Delivery',
      ],
      'Specials': [
        'Student Discount â€“ 15% Off',
        'NHS Discount',
        'Blue Light Discount',
        'Teacher Discount',
        'Buy 9 Coffees, Get 1 Free',
        'Earn Points Every Order',
        'Double Points Tuesday',
        'Birthday Free Meal',
      ],
      'Weekly Deals': [
        'Monday Burger Deal',
        'Tuesday Taco Deal',
        'Wednesday Wing Night',
        'Thursday Pizza Night',
        'Friday Family Feast',
        'Saturday Grill Special',
        'Sunday Roast Deal',
      ],
      'Seasonal': [
        'Summer Specials',
        'Christmas Meal Deals',
        'Valentine\'s Dinner',
        'Easter Offers',
        'Ramadan Specials',
        'Back to School Deals',
      ],
      'Flash Sales': [
        'Today Only â€“ 30% Off',
        'Weekend Special',
        '24-Hour Flash Deal',
        'Limited Time Offer',
        'First 100 Customers Only',
        'Order via App & Save 20%',
        'First Online Order â€“ 25% Off',
        'App Exclusive Combo',
        'Exclusive Coupon Code',
      ],
      'Popular': [
        'Kids Eat Free',
        'All You Can Eat',
        'Unlimited Wings',
        'Bottomless Soft Drinks',
        'Buy Any Pizza, Get the Second Half Price',
        'Any 3 Sides for Â£9.99',
        'Mix & Match Box',
        'Chef\'s Special Combo',
        'Early Bird Special',
        'Date Night Meal for Two',
      ]
    };

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => StickersBottomSheet(
        categories: stickerCategories,
        onStickerSelected: (sticker) {
          _pushUndoState();
          setState(() {
            _selectedStickers.add(sticker);
            _stickerPositions.add(const Offset(150, 200));
          });
          _notifyRenderManager();
          Navigator.pop(context);
        },
      ),
    );
  }

  void _openAIChatEditor() async {
    // Pause playback before opening chat screen
    _pausePlayback();

    // Find active background music clip
    final activeBGM = _audioClips.firstWhere(
      (c) => !c.isVoiceover && !c.audioName.startsWith('Voiceover'),
      orElse: () => AudioClip(
        id: '',
        audioName: '',
        artistName: '',
        audioUrl: '',
        startTime: Duration.zero,
        sourceDuration: Duration.zero,
        trimStart: Duration.zero,
        duration: Duration.zero,
        audioPlayer: AudioPlayer(),
      ),
    );
    final bool hasBGM = activeBGM.id.isNotEmpty;
    final double trimStartRatio = hasBGM && activeBGM.sourceDuration.inMilliseconds > 0
        ? (activeBGM.trimStart.inMilliseconds / activeBGM.sourceDuration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AIChatEditorScreen(
          videoClips: _videoClips,
          textClips: _textClips,
          selectedStickers: _selectedStickers,
          stickerPositions: _stickerPositions,
          stickerStartTimes: List.generate(_selectedStickers.length, (_) => Duration.zero),
          stickerDurations: List.generate(_selectedStickers.length, (_) => const Duration(seconds: 15)),
          stickerScales: _stickerScales,
          initialAudioName: hasBGM ? activeBGM.audioName : null,
          initialAudioArtist: hasBGM ? activeBGM.artistName : null,
          initialAudioImageUrl: hasBGM ? activeBGM.imageUrl : null,
          initialAudioUrl: hasBGM ? activeBGM.audioUrl : null,
          initialAudioTrimStart: trimStartRatio,
          initialAudioVideoStart: hasBGM ? (activeBGM.startTime.inMilliseconds / 1000.0) : 0.0,
          initialAudioTrimDuration: hasBGM ? (activeBGM.duration.inMilliseconds / 1000.0) : 15.0,
          initialChatAudioDurationMs: hasBGM ? activeBGM.sourceDuration.inMilliseconds.toDouble() : 0.0,
        ),
      ),
    );

    if (result != null && result is Map<String, dynamic>) {
      _pausePlayback();
      if (_videoController != null) {
        _videoController!.removeListener(_videoListener);
        _videoController!.dispose();
        _videoController = null;
      }
      _preloadedVideoController?.dispose();
      _preloadedVideoController = null;
      _preloadedVideoClipId = null;

      setState(() {
        _videoClips.clear();
        if (result['clips'] != null) {
          _videoClips.addAll(result['clips'] as List<VideoClip>);
        }

        _textClips.clear();
        if (result['texts'] != null) {
          _textClips.addAll(result['texts'] as List<TextClip>);
        }

        _selectedStickers.clear();
        if (result['stickers'] != null) {
          _selectedStickers.addAll(result['stickers'] as List<String>);
        }

        _stickerPositions.clear();
        if (result['positions'] != null) {
          _stickerPositions.addAll(result['positions'] as List<Offset>);
        }

        // Add or update background audio clip if returned
        if (result['selectedAudioUrl'] != null && (result['selectedAudioUrl'] as String).isNotEmpty) {
          final String title = result['selectedAudioName'] ?? 'Selected Audio';
          final String artist = result['selectedAudioArtist'] ?? 'Artist';
          final String? imgUrl = result['selectedAudioImageUrl'];
          final String url = result['selectedAudioUrl'];
          
          final double videoStartSec = result['audioVideoStart'] ?? 0.0;
          final double trimStartRatio = result['audioTrimStart'] ?? 0.0;
          final double trimDurationSec = result['audioTrimDuration'] ?? 15.0;
          final double chatAudioDurationMs = (result['chatAudioDurationMs'] ?? 0.0).toDouble();

          // Calculate exact trim start in milliseconds
          double maxSeekableMs = chatAudioDurationMs - (trimDurationSec * 1000.0);
          if (maxSeekableMs < 0) maxSeekableMs = 0;
          final double calculatedTrimStartMs = trimStartRatio * maxSeekableMs;

          // Remove any previous non-voiceover music clips to replace it
          _audioClips.removeWhere((c) => !c.isVoiceover && !c.audioName.startsWith('Voiceover'));

          final clipId = 'audio_${DateTime.now().millisecondsSinceEpoch}';
          final newClip = AudioClip(
            id: clipId,
            audioName: title,
            artistName: artist,
            imageUrl: imgUrl,
            audioUrl: url,
            startTime: Duration(milliseconds: (videoStartSec * 1000).round()),
            sourceDuration: Duration(milliseconds: chatAudioDurationMs.round() > 0 ? chatAudioDurationMs.round() : 300000),
            trimStart: Duration(milliseconds: calculatedTrimStartMs.round()),
            duration: Duration(milliseconds: (trimDurationSec * 1000).round()),
            audioPlayer: AudioPlayer(),
          );

          newClip.audioPlayer.setAudioContext(AudioContext(
            android: const AudioContextAndroid(
              contentType: AndroidContentType.music,
              usageType: AndroidUsageType.media,
              audioFocus: AndroidAudioFocus.none,
            ),
            iOS: AudioContextIOS(
              category: AVAudioSessionCategory.playback,
              options: const {AVAudioSessionOptions.mixWithOthers},
            ),
          )).catchError((_) {});

          newClip.isDownloading = true;
          _getOrCreateCachedAudio(newClip.audioUrl).then((path) {
            if (path != null) {
              setState(() {
                newClip.localPath = path;
                newClip.isDownloading = false;
              });
            }
          });

          _audioClips.add(newClip);
          _selectedAudioClipId = clipId;
          _selectedAudioName = title;
          _selectedAudioArtist = artist;
          _selectedAudioUrl = url;
        }

        _playheadTime = Duration.zero;
        _isVideoInitializing = false;
        _isInitialized = true;
        _isPlaying = false;
        _totalTime = _formatDuration(_totalDuration);
        _clampAllTracksToReelDuration();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _syncTimelineScrollPosition();
        });
      });

      if (_videoClips.isNotEmpty) {
        await _initializeVideo();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _syncTimelineScrollPosition();
        });
      }
    }
  }

  void _openAIGenerationScreen() async {
    _pausePlayback();

    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AIGenerationScreen(
          videoClips: _videoClips,
          textClips: _textClips,
          selectedStickers: _selectedStickers,
          stickerPositions: _stickerPositions,
        ),
      ),
    );

    if (result != null && result is Map<String, dynamic>) {
      _pausePlayback();
      if (_videoController != null) {
        _videoController!.removeListener(_videoListener);
        _videoController!.dispose();
        _videoController = null;
      }
      _preloadedVideoController?.dispose();
      _preloadedVideoController = null;
      _preloadedVideoClipId = null;

      setState(() {
        _videoClips.clear();
        if (result['clips'] != null) {
          _videoClips.addAll(result['clips'] as List<VideoClip>);
        }

        _textClips.clear();
        if (result['texts'] != null) {
          _textClips.addAll(result['texts'] as List<TextClip>);
        }

        _selectedStickers.clear();
        if (result['stickers'] != null) {
          _selectedStickers.addAll(result['stickers'] as List<String>);
        }

        _playheadTime = Duration.zero;
        _isVideoInitializing = false;
        _isInitialized = true;
        _isPlaying = false;
        _totalTime = _formatDuration(_totalDuration);
        _clampAllTracksToReelDuration();
      });

      if (_videoClips.isNotEmpty) {
        await _initializeVideo();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _syncTimelineScrollPosition();
        });
      }
    }
  }
  Widget _buildTransitionTargetWidget(VideoClip clip) {
    final bool clipFitMode = clip.isFitMode;
    Widget targetWidget;

    if (clip.isVideo) {
      final bool isSameVideoAsActive = _isControllerForClip(_videoController, clip) &&
          _videoController!.value.isInitialized;
      // After the controller swap, _preloadedVideoController is kept pointing at the
      // same controller as _videoController for 2 frames so the overlay renders live video.
      if (_preloadedVideoController != null && _preloadedVideoClipId == clip.id && _preloadedVideoController!.value.isInitialized) {
        final double ar = _preloadedVideoController!.value.aspectRatio > 0 ? _preloadedVideoController!.value.aspectRatio : (9 / 16);
        targetWidget = FittedBox(
          fit: clipFitMode ? BoxFit.contain : BoxFit.cover,
          child: SizedBox(
            width: 1000,
            height: 1000 / ar,
            child: VideoPlayer(_preloadedVideoController!),
          ),
        );
      } else if (isSameVideoAsActive && _videoController!.value.isInitialized) {
        final double ar = _videoController!.value.aspectRatio > 0 ? _videoController!.value.aspectRatio : (9 / 16);
        targetWidget = FittedBox(
          fit: clipFitMode ? BoxFit.contain : BoxFit.cover,
          child: SizedBox(
            width: 1000,
            height: 1000 / ar,
            child: VideoPlayer(_videoController!),
          ),
        );
      } else if (clip.thumbnailBytes != null && clip.thumbnailBytes!.isNotEmpty) {
        targetWidget = Image.memory(clip.thumbnailBytes!, fit: clipFitMode ? BoxFit.contain : BoxFit.cover, width: double.infinity, height: double.infinity);
      } else if (clip.mockUrl != null && clip.mockUrl!.isNotEmpty) {
        targetWidget = Image.network(clip.mockUrl!, fit: clipFitMode ? BoxFit.contain : BoxFit.cover, width: double.infinity, height: double.infinity);
      } else {
        targetWidget = Container(color: Colors.black);
      }
    } else {
      final rawPath = clip.mediaPath ?? '';
      final cleanPath = rawPath.startsWith('file://') ? rawPath.substring(7) : rawPath;
      if (cleanPath.isNotEmpty && File(cleanPath).existsSync()) {
        targetWidget = Image.file(File(cleanPath), fit: clipFitMode ? BoxFit.contain : BoxFit.cover, width: double.infinity, height: double.infinity);
      } else if (clip.thumbnailBytes != null && clip.thumbnailBytes!.isNotEmpty) {
        targetWidget = Image.memory(clip.thumbnailBytes!, fit: clipFitMode ? BoxFit.contain : BoxFit.cover, width: double.infinity, height: double.infinity);
      } else if (clip.mockUrl != null && clip.mockUrl!.isNotEmpty) {
        targetWidget = Image.network(clip.mockUrl!, fit: clipFitMode ? BoxFit.contain : BoxFit.cover, width: double.infinity, height: double.infinity);
      } else {
        targetWidget = Container(color: Colors.black);
      }
    }

    final ColorFilter? effectiveFilter = clip.colorFilter ?? _activeColorFilter;
    if (effectiveFilter != null) {
      targetWidget = ColorFiltered(
        colorFilter: effectiveFilter,
        child: targetWidget,
      );
    }

    final double effScale = clip.scale != 1.0 ? clip.scale : _videoScale;
    final double effRotation = clip.rotation != 0.0 ? clip.rotation : _videoRotation;
    final Offset effOffset = clip.offset != Offset.zero ? clip.offset : _videoOffset;

    if (effScale != 1.0 || effRotation != 0.0 || effOffset != Offset.zero) {
      targetWidget = Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..translate(effOffset.dx, effOffset.dy)
          ..rotateZ(effRotation)
          ..scale(effScale),
        child: SizedBox.expand(child: targetWidget),
      );
    } else {
      targetWidget = SizedBox.expand(child: targetWidget);
    }

    return targetWidget;
  }

  Widget _buildTransitionOverlayWidget(TransitionType type, double progress) {
    if (_currentPlayingVideoClip == null) return const SizedBox.shrink();

    // When we just swapped clips and are holding the overlay at progress=1.0 to mask the VideoPlayer warmup,
    // _currentPlayingVideoClip is ALREADY the target clip. In this case, we draw the target clip itself.
    // Otherwise, we draw the NEXT clip in the sequence.
    final targetClip = _isHoldingTransitionOverlay ? _currentPlayingVideoClip! : (() {
      final activeIndex = _videoClips.indexOf(_currentPlayingVideoClip!);
      if (activeIndex == -1 || activeIndex >= _videoClips.length - 1) {
        return null;
      }
      return _videoClips[activeIndex + 1];
    })();

    if (targetClip == null) return const SizedBox.shrink();

    final double backdropAlpha = (0.38 * math.sin(progress.clamp(0.0, 1.0) * math.pi)).clamp(0.0, 1.0);

    switch (type) {
      case TransitionType.none:
        return const SizedBox.shrink();
      case TransitionType.warp:
        final double warpProgress = progress.clamp(0.0, 1.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            Opacity(
              opacity: warpProgress > 0.05 ? 1.0 : warpProgress * 20.0,
              child: Transform(
                transform: Matrix4.identity()..scale(warpProgress.clamp(0.01, 1.0), 1.0),
                alignment: Alignment.center,
                child: _buildTransitionTargetWidget(targetClip),
              ),
            ),
          ],
        );
      case TransitionType.spin:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            ClipPath(
              clipper: RadialSweepClipper(progress),
              child: _buildTransitionTargetWidget(targetClip),
            ),
          ],
        );
      case TransitionType.zoom:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            ClipRect(
              child: Transform.scale(
                scale: progress.clamp(0.01, 1.0),
                child: _buildTransitionTargetWidget(targetClip),
              ),
            ),
          ],
        );
      case TransitionType.blur:
        final double sigma = (math.sin(progress * math.pi) * 16.0).clamp(0.05, 20.0);
        return Opacity(
          opacity: progress.clamp(0.0, 1.0),
          child: ClipRect(
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: 0.1),
              child: _buildTransitionTargetWidget(targetClip),
            ),
          ),
        );
      case TransitionType.fade:
      case TransitionType.crossFade:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha * 0.85)),
            Opacity(
              opacity: progress.clamp(0.0, 1.0),
              child: _buildTransitionTargetWidget(targetClip),
            ),
          ],
        );
      case TransitionType.slide:
      case TransitionType.slideLeft:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            FractionalTranslation(
              translation: Offset(1.0 - progress, 0.0),
              child: _buildTransitionTargetWidget(targetClip),
            ),
          ],
        );
      case TransitionType.wipe:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            ClipRect(
              clipper: WipeHorizontalClipper(progress),
              child: _buildTransitionTargetWidget(targetClip),
            ),
          ],
        );
      case TransitionType.glitch:
        final double jitter = math.sin(progress * 40.0) * 14.0 * (1.0 - progress);
        return Opacity(
          opacity: progress.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(jitter, 0),
            child: Stack(
              fit: StackFit.expand,
              children: [
                _buildTransitionTargetWidget(targetClip),
                if ((progress * 12).floor() % 2 == 0)
                  Container(color: const Color(0x3300F0FF)),
                if ((progress * 12).floor() % 3 == 0)
                  Container(color: const Color(0x33FF007F)),
              ],
            ),
          ),
        );
      case TransitionType.dissolve:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha * 0.85)),
            Opacity(
              opacity: progress.clamp(0.0, 1.0),
              child: _buildTransitionTargetWidget(targetClip),
            ),
          ],
        );
      case TransitionType.fadeToBlack:
        final double opacity = progress < 0.5 ? (progress * 2.0) : ((1.0 - progress) * 2.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            if (progress >= 0.5) _buildTransitionTargetWidget(targetClip),
            Container(
              color: Colors.black.withOpacity(opacity.clamp(0.0, 1.0)),
            ),
          ],
        );
      case TransitionType.fadeToWhite:
        final double opacity = progress < 0.5 ? (progress * 2.0) : ((1.0 - progress) * 2.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            if (progress >= 0.5) _buildTransitionTargetWidget(targetClip),
            Container(
              color: Colors.white.withOpacity(opacity.clamp(0.0, 1.0)),
            ),
          ],
        );
      case TransitionType.slideRight:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            FractionalTranslation(
              translation: Offset(progress - 1.0, 0.0),
              child: _buildTransitionTargetWidget(targetClip),
            ),
          ],
        );
      case TransitionType.slideUp:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            FractionalTranslation(
              translation: Offset(0.0, 1.0 - progress),
              child: _buildTransitionTargetWidget(targetClip),
            ),
          ],
        );
      case TransitionType.slideDown:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            FractionalTranslation(
              translation: Offset(0.0, progress - 1.0),
              child: _buildTransitionTargetWidget(targetClip),
            ),
          ],
        );
      case TransitionType.push:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            FractionalTranslation(
              translation: Offset(1.0 - progress, 0.0),
              child: _buildTransitionTargetWidget(targetClip),
            ),
          ],
        );
      case TransitionType.zoomIn:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            Opacity(
              opacity: progress.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: 0.8 + (progress * 0.2),
                child: _buildTransitionTargetWidget(targetClip),
              ),
            ),
          ],
        );
      case TransitionType.zoomOut:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            Opacity(
              opacity: progress.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: 1.2 - (progress * 0.2),
                child: _buildTransitionTargetWidget(targetClip),
              ),
            ),
          ],
        );
      case TransitionType.flash:
        final double opacity = progress < 0.5 ? (progress * 2.0) : ((1.0 - progress) * 2.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            Opacity(
              opacity: progress >= 0.5 ? 1.0 : 0.0,
              child: _buildTransitionTargetWidget(targetClip),
            ),
            Container(
              color: Colors.white.withOpacity(opacity.clamp(0.0, 1.0)),
            ),
          ],
        );
      case TransitionType.circleReveal:
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(backdropAlpha)),
            ClipOval(
              child: Center(
                child: FractionallySizedBox(
                  widthFactor: progress,
                  heightFactor: progress,
                  child: _buildTransitionTargetWidget(targetClip),
                ),
              ),
            ),
          ],
        );
    }
  }
}



const List<String> _textFonts = [
  'Modern',
  'Modern Bold',
  'Classic',
  'Classic Light',
  'Signature',
  'Editor',
  'Poster',
  'Bubble'
];

const List<Color> _textColors = [
  Colors.white,
  Colors.black,
  Colors.red,
  Colors.orange,
  Colors.yellow,
  Colors.green,
  Colors.blue,
  Colors.purple,
  Colors.pink,
];
