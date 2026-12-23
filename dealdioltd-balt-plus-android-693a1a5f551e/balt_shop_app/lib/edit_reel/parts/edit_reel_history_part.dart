part of '../../edit_reel_screen.dart';

extension EditReelHistoryPart on _EditReelScreenState {
  _EditorHistoryState _createHistorySnapshot() {
    return _EditorHistoryState(
      videoClips: _videoClips.map((c) => _VideoClipSnapshot.fromVideoClip(c)).toList(),
      audioClips: _audioClips.map((c) => _AudioClipSnapshot.fromAudioClip(c)).toList(),
      textClips: _textClips.map((c) => _TextClipSnapshot.fromTextClip(c)).toList(),
      selectedStickers: List<String>.from(_selectedStickers),
      stickerPositions: List<Offset>.from(_stickerPositions),
      stickerScales: List<double>.from(_stickerScales),
      stickerRotations: List<double>.from(_stickerRotations),
      isMuted: _isMuted,
      selectedFilterName: _selectedFilterName,
      activeColorFilter: _activeColorFilter,
      isFitMode: _isFitMode,
      videoScale: _videoScale,
      videoRotation: _videoRotation,
      videoOffset: _videoOffset,
      selectedVideoClipId: _selectedVideoClipId,
      selectedAudioClipId: _selectedAudioClipId,
      selectedTextClipId: _selectedTextClipId,
      playheadTime: _playheadTime,
    );
  }

  void _pushUndoState() {
    if (_isApplyingHistory) return;
    final snapshot = _createHistorySnapshot();
    _undoStack.add(snapshot);
    if (_undoStack.length > _maxHistoryLength) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
    if (mounted) setState(() {});
  }

  Future<void> _restoreHistoryState(_EditorHistoryState snapshot) async {
    _isApplyingHistory = true;
    _pausePlayback();

    // 1. Restore Video Clips
    _videoClips.clear();
    for (final s in snapshot.videoClips) {
      _videoClips.add(s.toVideoClip());
    }

    // 2. Restore Audio Clips (re-use / configure AudioPlayer safely)
    final Set<String> targetAudioIds = snapshot.audioClips.map((a) => a.id).toSet();
    for (final existing in _audioClips) {
      if (!targetAudioIds.contains(existing.id)) {
        final p = existing.audioPlayer;
        p.stop().catchError((_) {}).then((_) => p.dispose().catchError((_) {}));
      }
    }

    final List<AudioClip> restoredAudioClips = [];
    for (final asnap in snapshot.audioClips) {
      AudioClip? match;
      for (final existing in _audioClips) {
        if (existing.id == asnap.id) {
          match = existing;
          break;
        }
      }

      final AudioPlayer player = match?.audioPlayer ?? AudioPlayer();
      if (match == null) {
        player.setAudioContext(AudioContext(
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
      }

      final restoredClip = AudioClip(
        id: asnap.id,
        audioName: asnap.audioName,
        artistName: asnap.artistName,
        imageUrl: asnap.imageUrl,
        audioUrl: asnap.audioUrl,
        localPath: asnap.localPath ?? match?.localPath,
        startTime: asnap.startTime,
        sourceDuration: asnap.sourceDuration,
        trimStart: asnap.trimStart,
        duration: asnap.duration,
        volume: asnap.volume,
        audioPlayer: player,
        isVoiceover: asnap.isVoiceover,
      );

      if (restoredClip.localPath == null || !File(restoredClip.localPath!).existsSync()) {
        _getOrCreateCachedAudio(restoredClip.audioUrl).then((p) {
          if (p != null && mounted) {
            setState(() => restoredClip.localPath = p);
          }
        }).catchError((_) {});
      }

      restoredAudioClips.add(restoredClip);
    }
    _audioClips.clear();
    _audioClips.addAll(restoredAudioClips);

    // 3. Restore Text Clips
    _textClips.clear();
    for (final ts in snapshot.textClips) {
      _textClips.add(ts.toTextClip());
    }

    // 4. Restore Stickers
    _selectedStickers.clear();
    _selectedStickers.addAll(snapshot.selectedStickers);
    _stickerPositions.clear();
    _stickerPositions.addAll(snapshot.stickerPositions);
    _stickerScales.clear();
    _stickerScales.addAll(snapshot.stickerScales);
    _stickerRotations.clear();
    _stickerRotations.addAll(snapshot.stickerRotations);

    // 5. Restore Global States
    _isMuted = snapshot.isMuted;
    _selectedFilterName = snapshot.selectedFilterName;
    _activeColorFilter = snapshot.activeColorFilter;
    _isFitMode = snapshot.isFitMode;
    _videoScale = snapshot.videoScale;
    _videoRotation = snapshot.videoRotation;
    _videoOffset = snapshot.videoOffset;
    _selectedVideoClipId = snapshot.selectedVideoClipId;
    _selectedAudioClipId = snapshot.selectedAudioClipId;
    _selectedTextClipId = snapshot.selectedTextClipId;
    _playheadTime = snapshot.playheadTime;
    if (_totalDuration > Duration.zero && _playheadTime > _totalDuration) {
      _playheadTime = _totalDuration;
    }
    _currentTime = _formatDuration(_playheadTime);
    _totalTime = _formatDuration(_totalDuration);

    if (_selectedVideoClipId != null && !_videoClips.any((c) => c.id == _selectedVideoClipId)) {
      _selectedVideoClipId = _videoClips.isNotEmpty ? _videoClips.first.id : null;
    }

    // 6. Reset Video Controller & Initialize Active Clip
    if (_videoController != null) {
      _videoController!.removeListener(_videoListener);
      _videoController!.pause();
      _videoController!.dispose();
      _videoController = null;
    }
    _preloadedVideoController?.dispose();
    _preloadedVideoController = null;
    _preloadedVideoClipId = null;
    _currentPlayingVideoClip = null;
    _isInitialized = true;
    _isVideoInitializing = false;

    // Generate thumbnails for any clips missing them
    for (final clip in _videoClips) {
      if (clip.isVideo && clip.thumbnailBytes == null && clip.mediaPath != null) {
        _generateThumbnail(clip.mediaPath!).then((bytes) {
          if (bytes != null && mounted) {
            setState(() => clip.thumbnailBytes = bytes);
          }
        });
      }
    }

    // 7. Find and initialize active clip at restored playhead
    final active = _getActiveClipAt(_playheadTime);
    final VideoClip? activeClip = active['clip'];
    if (activeClip != null) {
      _currentPlayingVideoClip = activeClip;
      _selectedVideoClipId = activeClip.id;
      _isFitMode = activeClip.isFitMode;
      _videoOffset = activeClip.offset;
      _videoScale = activeClip.scale;
      _videoRotation = activeClip.rotation;

      if (activeClip.isVideo) {
        await _playActiveVideoClip(forceInit: true);
      }
    }

    _seekTimeline(_playheadTime, syncScroll: true);
    _notifyRenderManager(immediate: true);

    if (mounted) {
      setState(() {
        _isApplyingHistory = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncTimelineScrollPosition();
      });
    }
  }

  void _performUndo() {
    if (_undoStack.isEmpty) return;
    final currentState = _createHistorySnapshot();
    _redoStack.add(currentState);
    final previousState = _undoStack.removeLast();
    _restoreHistoryState(previousState);
  }

  void _performRedo() {
    if (_redoStack.isEmpty) return;
    final currentState = _createHistorySnapshot();
    _undoStack.add(currentState);
    final nextState = _redoStack.removeLast();
    _restoreHistoryState(nextState);
  }

  void _onInteractionStart({bool isOverlayDrag = false}) {
    _hideControlsTimer?.cancel();
    if (!_isUserInteracting || _isDraggingOverlay != isOverlayDrag) {
      if (!_isUserInteracting) {
        _pushUndoState();
      }
      setState(() {
        _isUserInteracting = true;
        _isDraggingOverlay = isOverlayDrag;
      });
    }
  }

  void _onInteractionEnd() {
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) {
        setState(() {
          _isUserInteracting = false;
          _isDraggingOverlay = false;
          _isHoveringTrash = false;
        });
      }
    });
  }

  bool _checkHoveringTrash(Offset globalPosition) {
    final double screenHeight = MediaQuery.of(context).size.height;
    final double screenWidth = MediaQuery.of(context).size.width;
    final bool isNearBottom = globalPosition.dy > screenHeight - 150;
    final bool isCentered = (globalPosition.dx - (screenWidth / 2)).abs() < 130;
    return isNearBottom && isCentered;
  }

  Future<void> _checkAdminRole() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final email = (prefs.getString('userEmail') ?? '').trim().toLowerCase();
      final name = (prefs.getString('userName') ?? '').trim().toLowerCase();
      final role = (prefs.getString('userRole') ?? '').trim().toLowerCase();
      if (email == 'admin123@gmail.com' ||
          email == 'admin123' ||
          name == 'admin123' ||
          role == 'admin' ||
          email.startsWith('admin123@')) {
        if (mounted) {
          setState(() {
            _isAdmin = true;
          });
        }
      }
    } catch (_) {}
  }
}
