part of '../../edit_reel_screen.dart';

extension EditReelTimelinePart on _EditReelScreenState {
  void _validateAllTransitions() {
    if (_videoClips.isEmpty) return;
    _videoClips.first.transition = null;
    for (int i = 1; i < _videoClips.length; i++) {
      final clip = _videoClips[i];
      if (clip.transition != null && clip.transition!.type != TransitionType.none) {
        final prevClip = _videoClips[i - 1];
        final double maxAllowed = math.min(
          prevClip.timelineDuration.inMilliseconds / 1000.0,
          clip.timelineDuration.inMilliseconds / 1000.0,
        ) * 0.8;
        if (maxAllowed < 0.1) {
          clip.transition = null;
        } else {
          clip.transition!.durationSec = clip.transition!.durationSec.clamp(0.1, math.min(2.0, maxAllowed));
        }
      }
    }
  }

  void _deleteSelectedItem() {
    _pushUndoState();
    setState(() {
      if (_selectedVideoClipId != null && _videoClips.length > 1) {
        final deletedId = _selectedVideoClipId;
        if (_preloadedVideoClipId == deletedId) {
          _preloadedVideoController?.dispose();
          _preloadedVideoController = null;
          _preloadedVideoClipId = null;
        }
        if (_currentPlayingVideoClip?.id == deletedId) {
          _videoController?.removeListener(_videoListener);
          _videoController?.pause();
          _videoController?.dispose();
          _videoController = null;
          _currentPlayingVideoClip = null;
        }
        _videoClips.removeWhere((c) => c.id == deletedId);
        if (_videoClips.isNotEmpty) {
          _validateAllTransitions();
          _selectedVideoClipId = _videoClips.first.id;
          _currentPlayingVideoClip = _videoClips.first;
        }
        _totalTime = _formatDuration(_totalDuration);
        _playActiveVideoClip(forceInit: true);
      } else if (_selectedAudioClipId != null) {
        final clip = _audioClips.firstWhere((c) => c.id == _selectedAudioClipId);
        final p = clip.audioPlayer;
        p.stop().catchError((_) {}).then((_) => p.dispose().catchError((_) {}));
        _audioClips.removeWhere((c) => c.id == _selectedAudioClipId);
        _selectedAudioClipId = null;
      } else if (_selectedTextClipId != null) {
        _textClips.removeWhere((c) => c.id == _selectedTextClipId);
        _selectedTextClipId = null;
      }
      _totalTime = _formatDuration(_totalDuration);
    });
    _notifyRenderManager(immediate: true);
  }

  void _cutSelectedItem() {
    _pushUndoState();
    if (_selectedVideoClipId != null) {
      final clipIndex = _videoClips.indexWhere((c) => c.id == _selectedVideoClipId);
      if (clipIndex != -1) {
        final clip = _videoClips[clipIndex];
        final int clipDurationMs = clip.timelineDuration.inMilliseconds;
        const int minGuardMs = 500;

        // Clip must be at least 2x guard (1 second) to be splittable
        if (clipDurationMs < minGuardMs * 2) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Clip is too short to split'),
              duration: Duration(seconds: 1),
            ),
          );
          return;
        }

        // Pause playback before splitting to avoid MediaCodec race conditions
        final bool wasPlaying = _isPlaying;
        if (_isPlaying) {
          _togglePlayback();
        }

        // Calculate the timeline start of the *selected* clip
        Duration clipStart = Duration.zero;
        for (int i = 0; i < clipIndex; i++) {
          clipStart += _videoClips[i].timelineDuration;
        }

        // Determine the split point
        final clipEndTime = clipStart + clip.timelineDuration;
        Duration splitPlayhead = _playheadTime;

        // If playhead is outside the selected clip, use the midpoint
        if (splitPlayhead < clipStart || splitPlayhead >= clipEndTime) {
          splitPlayhead = clipStart + Duration(milliseconds: clipDurationMs ~/ 2);
        }

        // Clamp the split point to stay within the safe zone (500ms from each edge)
        int elapsedMs = (splitPlayhead - clipStart).inMilliseconds;
        elapsedMs = elapsedMs.clamp(minGuardMs, clipDurationMs - minGuardMs);

        final splitSourceMs = clip.trimStart.inMilliseconds + (elapsedMs * clip.speed).round();
        
        final leftClip = VideoClip(
          id: 'clip_split_L_${DateTime.now().millisecondsSinceEpoch}',
          mediaPath: clip.mediaPath,
          mockUrl: clip.mockUrl,
          thumbnailBytes: clip.thumbnailBytes,
          sourceDuration: clip.sourceDuration,
          trimStart: clip.trimStart,
          trimEnd: Duration(milliseconds: splitSourceMs),
          speed: clip.speed,
          isFitMode: clip.isFitMode,
          volume: clip.volume,
          filterName: clip.filterName,
          colorFilter: clip.colorFilter,
          isVideo: clip.isVideo,
          transition: clip.transition != null
              ? TransitionInfo(type: clip.transition!.type, durationSec: clip.transition!.durationSec)
              : null,
        );

        final rightClip = VideoClip(
          id: 'clip_split_R_${DateTime.now().millisecondsSinceEpoch}',
          mediaPath: clip.mediaPath,
          mockUrl: clip.mockUrl,
          thumbnailBytes: clip.thumbnailBytes,
          sourceDuration: clip.sourceDuration,
          trimStart: Duration(milliseconds: splitSourceMs),
          trimEnd: clip.trimEnd,
          speed: clip.speed,
          isFitMode: clip.isFitMode,
          volume: clip.volume,
          filterName: clip.filterName,
          colorFilter: clip.colorFilter,
          isVideo: clip.isVideo,
          transition: null,
        );

        setState(() {
          _videoClips.removeAt(clipIndex);
          _videoClips.insert(clipIndex, leftClip);
          _videoClips.insert(clipIndex + 1, rightClip);
          _validateAllTransitions();
          _selectedVideoClipId = rightClip.id;
          _totalTime = _formatDuration(_totalDuration);
        });
        _notifyRenderManager();
        _playActiveVideoClip(forceInit: true);
      }
    } else if (_selectedAudioClipId != null) {
      final clipIndex = _audioClips.indexWhere((c) => c.id == _selectedAudioClipId);
      if (clipIndex != -1) {
        final clip = _audioClips[clipIndex];
        final int clipDurationMs = clip.duration.inMilliseconds;
        const int minGuardMs = 500;

        // Clip must be at least 2x guard (1 second) to be splittable
        if (clipDurationMs < minGuardMs * 2) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Audio clip is too short to split'),
              duration: Duration(seconds: 1),
            ),
          );
          return;
        }

        // If the playhead is outside the selected audio clip, use the midpoint
        final clipEndTime = clip.startTime + clip.duration;
        Duration splitPlayhead = _playheadTime;
        if (splitPlayhead < clip.startTime || splitPlayhead >= clipEndTime) {
          splitPlayhead = clip.startTime + Duration(milliseconds: clipDurationMs ~/ 2);
        }

        // Clamp the split point to stay within the safe zone
        int elapsedMs = (splitPlayhead - clip.startTime).inMilliseconds;
        elapsedMs = elapsedMs.clamp(minGuardMs, clipDurationMs - minGuardMs);

        {
          final baseAudioName = clip.audioName.replaceAll(RegExp(r'\s*\(Part\s*\d+\)'), '').trim();
          final leftClip = AudioClip(
            id: 'audio_split_L_${DateTime.now().millisecondsSinceEpoch}',
            audioName: '$baseAudioName (Part 1)',
            artistName: clip.artistName,
            imageUrl: clip.imageUrl,
            audioUrl: clip.audioUrl,
            localPath: clip.localPath,
            startTime: clip.startTime,
            sourceDuration: clip.sourceDuration,
            trimStart: clip.trimStart,
            duration: Duration(milliseconds: elapsedMs),
            volume: clip.volume,
            audioPlayer: AudioPlayer(),
          );
          leftClip.audioPlayer.setAudioContext(AudioContext(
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

          final rightClip = AudioClip(
            id: 'audio_split_R_${DateTime.now().millisecondsSinceEpoch}',
            audioName: '$baseAudioName (Part 2)',
            artistName: clip.artistName,
            imageUrl: clip.imageUrl,
            audioUrl: clip.audioUrl,
            localPath: clip.localPath,
            startTime: clip.startTime + Duration(milliseconds: elapsedMs),
            sourceDuration: clip.sourceDuration,
            trimStart: clip.trimStart + Duration(milliseconds: elapsedMs),
            duration: clip.duration - Duration(milliseconds: elapsedMs),
            volume: clip.volume,
            audioPlayer: AudioPlayer(),
          );
          rightClip.audioPlayer.setAudioContext(AudioContext(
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

          setState(() {
            final p = clip.audioPlayer;
            p.stop().catchError((_) {}).then((_) => p.dispose().catchError((_) {}));
            _audioClips.removeAt(clipIndex);
            _audioClips.insert(clipIndex, leftClip);
            _audioClips.insert(clipIndex + 1, rightClip);
            _selectedAudioClipId = rightClip.id;
          });
          _syncAudioTracks();
        }
      }
    } else if (_selectedTextClipId != null) {
      final clipIndex = _textClips.indexWhere((c) => c.id == _selectedTextClipId);
      if (clipIndex != -1) {
        final clip = _textClips[clipIndex];
        final int clipDurationMs = clip.duration.inMilliseconds;
        const int minGuardMs = 500;

        // Clip must be at least 2x guard (1 second) to be splittable
        if (clipDurationMs < minGuardMs * 2) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Text clip is too short to split'),
              duration: Duration(seconds: 1),
            ),
          );
          return;
        }

        // If the playhead is outside the selected text clip, use the midpoint
        final clipEndTime = clip.startTime + clip.duration;
        Duration splitPlayhead = _playheadTime;
        if (splitPlayhead < clip.startTime || splitPlayhead >= clipEndTime) {
          splitPlayhead = clip.startTime + Duration(milliseconds: clipDurationMs ~/ 2);
        }

        // Clamp the split point to stay within the safe zone
        int elapsedMs = (splitPlayhead - clip.startTime).inMilliseconds;
        elapsedMs = elapsedMs.clamp(minGuardMs, clipDurationMs - minGuardMs);

        final leftClip = TextClip(
          id: 'text_split_L_${DateTime.now().millisecondsSinceEpoch}',
          text: clip.text,
          startTime: clip.startTime,
          duration: Duration(milliseconds: elapsedMs),
          color: clip.color,
          fontSize: clip.fontSize,
          fontFamily: clip.fontFamily,
          position: clip.position,
          alignment: clip.alignment,
          hasBackground: clip.hasBackground,
          effect: clip.effect,
          animation: clip.animation,
          rotation: clip.rotation,
          scale: clip.scale,
        );

        final rightClip = TextClip(
          id: 'text_split_R_${DateTime.now().millisecondsSinceEpoch}',
          text: clip.text,
          startTime: clip.startTime + Duration(milliseconds: elapsedMs),
          duration: clip.duration - Duration(milliseconds: elapsedMs),
          color: clip.color,
          fontSize: clip.fontSize,
          fontFamily: clip.fontFamily,
          position: clip.position,
          alignment: clip.alignment,
          hasBackground: clip.hasBackground,
          effect: clip.effect,
          animation: clip.animation,
          rotation: clip.rotation,
          scale: clip.scale,
        );

        setState(() {
          _textClips.removeAt(clipIndex);
          _textClips.insert(clipIndex, leftClip);
          _textClips.insert(clipIndex + 1, rightClip);
          _selectedTextClipId = rightClip.id;
        });
      }
    }
    _notifyRenderManager(immediate: true);
  }

  void _showVolumeSlider() {
    double currentVol = 1.0;
    if (_selectedVideoClipId != null) {
      final clip = _videoClips.firstWhere((c) => c.id == _selectedVideoClipId);
      currentVol = clip.volume;
    } else if (_selectedAudioClipId != null) {
      final clip = _audioClips.firstWhere((c) => c.id == _selectedAudioClipId);
      currentVol = clip.volume;
    }

    _pushUndoState();

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Adjust Volume', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              Slider(
                value: currentVol,
                onChangeEnd: (_) {
                  _notifyRenderManager();
                },
                onChanged: (val) {
                  setModalState(() {
                    currentVol = val;
                  });
                  setState(() {
                    if (_selectedVideoClipId != null) {
                      final clip = _videoClips.firstWhere((c) => c.id == _selectedVideoClipId);
                      clip.volume = val;
                      _videoController?.setVolume(val * (_isMuted ? 0.0 : 1.0));
                    } else if (_selectedAudioClipId != null) {
                      final clip = _audioClips.firstWhere((c) => c.id == _selectedAudioClipId);
                      clip.volume = val;
                      clip.audioPlayer.setVolume(val * (_isAudioTrackMuted ? 0.0 : 1.0));
                    }
                  });
                },
              ),
              Text('${(currentVol * 100).round()}%', style: const TextStyle(color: Colors.white70)),
            ],
          ),
        ),
      ),
    );
  }

  void _showSpeedSlider() {
    if (_selectedVideoClipId == null) return;
    final clip = _videoClips.firstWhere((c) => c.id == _selectedVideoClipId);
    double currentSpeed = clip.speed;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Adjust Playback Speed', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [0.5, 1.0, 1.5, 2.0].map((s) {
                  final isSel = currentSpeed == s;
                  return ElevatedButton(
                    onPressed: () {
                      _pushUndoState();
                      setModalState(() {
                        currentSpeed = s;
                      });
                      setState(() {
                        clip.speed = s;
                        _totalTime = _formatDuration(_totalDuration);
                      });
                      if (_selectedVideoClipId == clip.id) {
                        _videoController?.setPlaybackSpeed(s);
                      }
                      _notifyRenderManager(immediate: true);
                      Navigator.pop(context);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isSel ? Colors.white : Colors.white12,
                      foregroundColor: isSel ? Colors.black : Colors.white,
                    ),
                    child: Text('${s}x'),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _addVideoClip() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Add Video Clip',
              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            ListTile(
              leading: const Icon(Icons.video_collection_rounded, color: Colors.blue),
              title: const Text('Oceans (Mock Clip)', style: TextStyle(color: Colors.white)),
              subtitle: const Text('5 seconds duration', style: TextStyle(color: Colors.white54)),
              onTap: () {
                _appendMockVideoClip('https://vjs.zencdn.net/v/oceans.mp4', const Duration(seconds: 5));
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.video_library_rounded, color: Colors.green),
              title: const Text('Forest Stream (Mock Clip)', style: TextStyle(color: Colors.white)),
              subtitle: const Text('8 seconds duration', style: TextStyle(color: Colors.white54)),
              onTap: () {
                _appendMockVideoClip('https://assets.mixkit.co/videos/preview/mixkit-forest-stream-in-the-sunlight-529-large.mp4', const Duration(seconds: 8));
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _autoExtendAudioClips(Duration prevTotal, Duration newTotal) {
    if (newTotal <= prevTotal) return;
    for (final ac in _audioClips) {
      if (ac.isVoiceover) continue;
      final acEnd = ac.startTime + ac.duration;
      if (ac.startTime == Duration.zero || acEnd >= prevTotal - const Duration(milliseconds: 500)) {
        final remainingTotal = newTotal - ac.startTime;
        final maxSourceDur = ac.sourceDuration > Duration.zero ? ac.sourceDuration : remainingTotal;
        final candidateDur = remainingTotal < maxSourceDur ? remainingTotal : maxSourceDur;
        if (candidateDur > ac.duration) {
          ac.duration = candidateDur;
        }
      }
    }
  }

  void _appendMockVideoClip(String url, Duration duration) {
    _pushUndoState();
    final prevTotal = _totalDuration;
    setState(() {
      final clip = VideoClip(
        id: 'clip_${DateTime.now().millisecondsSinceEpoch}',
        mockUrl: url,
        sourceDuration: duration,
        trimStart: Duration.zero,
        trimEnd: duration,
      );
      _videoClips.add(clip);
      _selectedVideoClipId = clip.id;
      _totalTime = _formatDuration(_totalDuration);
      _autoExtendAudioClips(prevTotal, _totalDuration);
    });
    _playActiveVideoClip();
    _syncAudioTracks();
  }

  /// Opens the system gallery, picks a video, and inserts it at [insertIndex]
  /// in _videoClips. Pass 0 to prepend, _videoClips.length to append,
  /// or any index in between to insert between two existing clips.
  Future<void> _insertVideoClipAt(int insertIndex) async {
    _pushUndoState();
    final wasPaused = !_isPlaying;
    if (_isPlaying) {
      setState(() => _isPlaying = false);
      await _videoController?.pause();
    }

    try {
      final picker = ImagePicker();
      final XFile? picked = await picker.pickVideo(
        source: ImageSource.gallery,
        maxDuration: const Duration(minutes: 5),
      );
      if (picked == null || _isDisposed) return;

      final file = File(picked.path);

      // Clear any obsolete preloaded controller
      _preloadedVideoController?.dispose();
      _preloadedVideoController = null;
      _preloadedVideoClipId = null;

      // Dispose stale video controller before initializing the newly picked video
      if (_videoController != null) {
        _videoController!.removeListener(_videoListener);
        _videoController!.pause();
        _videoController!.dispose();
        _videoController = null;
      }

      final probe = VideoPlayerController.file(file);
      try {
        await probe.initialize();
      } catch (_) {
        probe.dispose();
        if (!_isDisposed && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not read video file.')),
          );
        }
        return;
      }
      final Duration sourceDuration = probe.value.duration;

      if (sourceDuration <= Duration.zero || _isDisposed) {
        probe.dispose();
        return;
      }

      probe.setLooping(false);
      probe.addListener(_videoListener);
      _videoController = probe;

      final newClip = VideoClip(
        id: 'clip_${DateTime.now().millisecondsSinceEpoch}',
        mediaPath: picked.path,
        sourceDuration: sourceDuration,
        trimStart: Duration.zero,
        trimEnd: sourceDuration,
        thumbnailBytes: null,
      );

      final prevTotal = _totalDuration;
      setState(() {
        final idx = insertIndex.clamp(0, _videoClips.length);
        _videoClips.insert(idx, newClip);
        _validateAllTransitions();
        _selectedVideoClipId = newClip.id;
        _currentPlayingVideoClip = newClip;
        _isInitialized = true;
        _totalTime = _formatDuration(_totalDuration);
        _autoExtendAudioClips(prevTotal, _totalDuration);
      });

      _generateThumbnail(newClip.mediaPath!).then((bytes) {
        if (bytes != null && !_isDisposed) {
          setState(() {
            newClip.thumbnailBytes = bytes;
          });
        }
      });

      // Seek playhead to the start of the newly inserted clip so it
      // immediately becomes the active clip.
      Duration insertedStart = Duration.zero;
      for (int i = 0; i < _videoClips.indexOf(newClip); i++) {
        insertedStart += _videoClips[i].timelineDuration;
      }
      setState(() {
        _playheadTime = insertedStart;
        _currentTime = _formatDuration(_playheadTime);
        _isPlaying = !wasPaused;
      });
      await _playActiveVideoClip(forceInit: true);
      if (_isPlaying && !_isDisposed) {
        _startPlaybackTicker();
        _syncAudioTracks();
      }
      _notifyRenderManager(immediate: true);
    } catch (e) {
      debugPrint('_insertVideoClipAt error: $e');
    }
  }

  Future<void> _insertImageClipAt(int insertIndex) async {
    _pushUndoState();
    final wasPaused = !_isPlaying;
    if (_isPlaying) {
      setState(() => _isPlaying = false);
      await _videoController?.pause();
    }

    try {
      final picker = ImagePicker();
      final XFile? picked = await picker.pickImage(
        source: ImageSource.gallery,
      );
      if (picked == null || _isDisposed) return;

      Uint8List? thumbBytes;
      try {
        thumbBytes = File(picked.path).readAsBytesSync();
      } catch (_) {}

      final newClip = VideoClip(
        id: 'clip_${DateTime.now().millisecondsSinceEpoch}',
        mediaPath: picked.path,
        thumbnailBytes: thumbBytes,
        sourceDuration: const Duration(seconds: 5),
        trimStart: Duration.zero,
        trimEnd: const Duration(seconds: 5),
        isVideo: false,
      );

      final prevTotal = _totalDuration;
      setState(() {
        final idx = insertIndex.clamp(0, _videoClips.length);
        _videoClips.insert(idx, newClip);
        _validateAllTransitions();
        _selectedVideoClipId = newClip.id;
        _currentPlayingVideoClip = newClip;
        _totalTime = _formatDuration(_totalDuration);
        _autoExtendAudioClips(prevTotal, _totalDuration);
      });

      // Clear any obsolete preloaded controller
      _preloadedVideoController?.dispose();
      _preloadedVideoController = null;
      _preloadedVideoClipId = null;

      Duration insertedStart = Duration.zero;
      for (int i = 0; i < _videoClips.indexOf(newClip); i++) {
        insertedStart += _videoClips[i].timelineDuration;
      }
      setState(() {
        _playheadTime = insertedStart;
        _currentTime = _formatDuration(_playheadTime);
        _isPlaying = !wasPaused;
      });
      await _playActiveVideoClip(forceInit: true);
      if (_isPlaying && !_isDisposed) {
        _startPlaybackTicker();
        _syncAudioTracks();
      }
      _notifyRenderManager(immediate: true);
    } catch (e) {
      debugPrint('_insertImageClipAt error: $e');
    }
  }

  List<Widget> _buildTimelineContextTools() {
    if (_selectedVideoClipId != null) {
      return [
        GestureDetector(
          onTap: () {
            setState(() {
              _selectedVideoClipId = null;
              _isVideoSelected = false;
            });
          },
          child: Container(
            width: 40,
            height: 60,
            alignment: Alignment.center,
            color: Colors.transparent,
            child: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
          ),
        ),
        _buildBottomTool(Icons.delete_outline_rounded, 'Delete', onTap: _deleteSelectedItem),
        _buildBottomTool(Icons.content_cut_rounded, 'Split', onTap: _cutSelectedItem),
        _buildBottomTool(Icons.volume_up_outlined, 'Volume', onTap: _showVolumeSlider),
        _buildBottomTool(Icons.speed_rounded, 'Speed', onTap: _showSpeedSlider),
        _buildBottomTool(Icons.crop_free_rounded, 'Fit/Fill', onTap: () {
          setState(() {
            _isFitMode = !_isFitMode;
            if (_selectedVideoClipId != null) {
              final clip = _videoClips.firstWhere((c) => c.id == _selectedVideoClipId);
              clip.isFitMode = _isFitMode;
            } else {
              for (final c in _videoClips) {
                c.isFitMode = _isFitMode;
              }
            }
          });
          _notifyRenderManager();
        }),
        _buildBottomTool(Icons.palette_outlined, 'Filter', onTap: _openFiltersDialog),
      ];
    } else if (_selectedAudioClipId != null) {
      return [
        GestureDetector(
          onTap: () => setState(() => _selectedAudioClipId = null),
          child: Container(
            width: 40,
            height: 60,
            alignment: Alignment.center,
            color: Colors.transparent,
            child: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
          ),
        ),
        _buildBottomTool(Icons.delete_outline_rounded, 'Delete', onTap: _deleteSelectedItem),
        _buildBottomTool(Icons.content_cut_rounded, 'Split', onTap: _cutSelectedItem),
        _buildBottomTool(Icons.volume_up_outlined, 'Volume', onTap: _showVolumeSlider),
      ];
    } else if (_selectedTextClipId != null) {
      return [
        GestureDetector(
          onTap: () => setState(() => _selectedTextClipId = null),
          child: Container(
            width: 40,
            height: 60,
            alignment: Alignment.center,
            color: Colors.transparent,
            child: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
          ),
        ),
        _buildBottomTool(Icons.delete_outline_rounded, 'Delete', onTap: _deleteSelectedItem),
        _buildBottomTool(Icons.content_cut_rounded, 'Split', onTap: _cutSelectedItem),
        _buildBottomTool(Icons.edit_rounded, 'Edit', onTap: () {
          final clip = _textClips.firstWhere((c) => c.id == _selectedTextClipId);
          _openTextDialog(clip: clip);
        }),
      ];
    } else {
      return [
        _buildToolButton(Icons.music_note_rounded, 'Audio', onTap: _openAudioDialog),
        _buildToolButton(Icons.text_fields_rounded, 'Text', onTap: _openTextDialog),
        _buildToolButton(
          _isVoiceRecording ? Icons.mic : Icons.mic_none_rounded,
          'Voice',
          color: _isVoiceRecording ? Colors.red : Colors.white,
          onTap: _toggleVoiceover,
        ),
        _buildToolButton(
          _captionsEnabled ? Icons.closed_caption : Icons.closed_caption_outlined,
          'Captions',
          color: _captionsEnabled ? Colors.green : Colors.white,
          onTap: () {
            setState(() {
              _captionsEnabled = !_captionsEnabled;
            });
          },
        ),
        _buildToolButton(Icons.emoji_emotions_outlined, 'Stickers', onTap: _openStickersDialog),
        _buildToolButton(
          Icons.chat_bubble_outline_rounded,
          'AI Chat',
          onTap: _openAIChatEditor,
        ),
        _buildToolButton(
          Icons.auto_awesome,
          'AI Gen/Edit',
          onTap: _openAIGenerationScreen,
        ),
        _buildToolButton(Icons.color_lens_outlined, 'Filters', onTap: _openFiltersDialog),
      ];
    }
  }
  Widget _buildBottomTool(IconData icon, String label, {VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 64,
        height: 60,
        decoration: BoxDecoration(
          color: const Color(0xFF1E1F24),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 20),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w500),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAddAudioPlaceholder() {
    const double leadWidth = 18.0;
    final double timelineWidth = (_totalDuration.inMilliseconds / 1000.0) * _pixelsPerSecond;
    return Padding(
      padding: const EdgeInsets.only(left: leadWidth),
      child: GestureDetector(
        onTap: _openAudioDialog,
        child: Container(
          height: 32,
          width: timelineWidth.clamp(96.0, double.infinity),
          padding: const EdgeInsets.symmetric(horizontal: 8.0),
          decoration: BoxDecoration(
            color: const Color(0xFF202126),
            borderRadius: BorderRadius.circular(6),
          ),
          child: const ClipRect(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add, color: Colors.white54, size: 14),
                SizedBox(width: 4),
                Flexible(
                  child: Text(
                    'Add audio',
                    style: TextStyle(color: Colors.white54, fontSize: 11),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAddTextPlaceholder() {
    const double leadWidth = 18.0;
    final double timelineWidth = (_totalDuration.inMilliseconds / 1000.0) * _pixelsPerSecond;
    return Padding(
      padding: const EdgeInsets.only(left: leadWidth),
      child: GestureDetector(
        onTap: () => _openTextDialog(),
        child: Container(
          height: 32,
          width: timelineWidth.clamp(96.0, double.infinity),
          padding: const EdgeInsets.symmetric(horizontal: 8.0),
          decoration: BoxDecoration(
            color: const Color(0xFF202126),
            borderRadius: BorderRadius.circular(6),
          ),
          child: const ClipRect(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add, color: Colors.white54, size: 14),
                SizedBox(width: 4),
                Flexible(
                  child: Text(
                    'Add text',
                    style: TextStyle(color: Colors.white54, fontSize: 11),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTimelineRuler() {
    const double leadWidth = 18.0;
    final double durationSeconds = _totalDuration.inMilliseconds / 1000.0;
    final double trackWidth = durationSeconds * _pixelsPerSecond;
    return SizedBox(
      height: 28,
      width: trackWidth + leadWidth,
      child: Stack(
        clipBehavior: Clip.none,
        children: List.generate(durationSeconds.ceil() + 1, (s) {
          final double x = leadWidth + (s * _pixelsPerSecond);
          return Positioned(
            left: s == 0 ? (leadWidth - 10.0) : (x - 20.0),
            width: s == 0 ? 20.0 : 40.0,
            top: 0,
            bottom: 0,
            child: Container(
              alignment: Alignment.center,
              child: s % 2 != 0
                  ? Text(
                      '${s}s',
                      style: const TextStyle(color: Colors.white38, fontSize: 9, fontWeight: FontWeight.bold),
                    )
                  : Container(
                      width: 4,
                      height: 4,
                      decoration: const BoxDecoration(color: Colors.white38, shape: BoxShape.circle),
                    ),
            ),
          );
        }),
      ),
    );
  }



  void _openTransitionSelectorSheet(int targetClipIndex) {
    if (_videoClips.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Transitions require at least 2 clips. Use Split or Insert to add another clip.'),
          backgroundColor: Color(0xFF2C2C2E),
          duration: Duration(seconds: 3),
        ),
      );
      return;
    }
    
    int clipIndex = targetClipIndex;
    if (clipIndex <= 0) clipIndex = 1;
    if (clipIndex >= _videoClips.length) clipIndex = _videoClips.length - 1;

    final clip = _videoClips[clipIndex];
    final prevClip = _videoClips[clipIndex - 1];
    
    // Prevent transitions from exceeding available clip duration (up to 80% of shorter clip)
    final double maxAllowed = math.min(
      prevClip.timelineDuration.inMilliseconds / 1000.0,
      clip.timelineDuration.inMilliseconds / 1000.0,
    ) * 0.8;
    final double maxDuration = math.max(0.2, math.min(2.0, maxAllowed));

    TransitionType selectedType = clip.transition?.type ?? TransitionType.warp;
    double selectedDuration = (clip.transition?.durationSec ?? 0.5).clamp(0.1, maxDuration);

    final initialTransition = clip.transition != null 
        ? TransitionInfo(type: clip.transition!.type, durationSec: clip.transition!.durationSec) 
        : null;
    bool isConfirmed = false;

    // Boundary timestamp for live transition looping preview
    Duration cutTime = Duration.zero;
    for (int i = 0; i < clipIndex; i++) {
      cutTime += _videoClips[i].timelineDuration;
    }
    final loopStart = cutTime - const Duration(milliseconds: 1000) < Duration.zero 
        ? Duration.zero 
        : cutTime - const Duration(milliseconds: 1000);
    final loopEnd = cutTime + const Duration(milliseconds: 1100);

    Timer? loopTimer;
    void startLivePreviewLoop() {
      loopTimer?.cancel();
      _seekTimeline(loopStart, syncScroll: false);
      if (!_isPlaying) {
        _togglePlayback();
      }
      loopTimer = Timer.periodic(const Duration(milliseconds: 40), (_) {
        if (!mounted) return;
        final currentPos = _playheadTime;
        if (currentPos >= loopEnd || currentPos < loopStart) {
          _seekTimeline(loopStart, syncScroll: false);
        }
      });
    }

    startLivePreviewLoop();

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF141416),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
        ),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final activeMeta = kAvailableTransitions.firstWhere(
              (m) => m.type == selectedType,
              orElse: () => const TransitionEffectMeta(
                type: TransitionType.none,
                name: 'None',
                icon: Icons.block_flipped,
                gradientColors: [Color(0xFF2C2C2E), Color(0xFF1A1A1A)],
              ),
            );

            return SafeArea(
              child: Container(
                padding: const EdgeInsets.only(top: 10, bottom: 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Drag Handle Pill
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Horizontal Carousel of Transition Circles
                    SizedBox(
                      height: 82,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: kAvailableTransitions.length + 1,
                        itemBuilder: (context, index) {
                          if (index == 0) {
                            // None / Remove Button
                            final bool isSel = selectedType == TransitionType.none;
                            return GestureDetector(
                              onTap: () {
                                setModalState(() {
                                  selectedType = TransitionType.none;
                                  clip.transition = null;
                                  _activeTransitionType = null;
                                });
                                _seekTimeline(loopStart, syncScroll: false);
                              },
                              child: Container(
                                width: isSel ? 64 : 52,
                                height: isSel ? 64 : 52,
                                margin: const EdgeInsets.symmetric(horizontal: 6),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: const Color(0xFF222328),
                                  border: Border.all(
                                    color: isSel ? Colors.white : Colors.white12,
                                    width: isSel ? 3.0 : 1.0,
                                  ),
                                ),
                                child: Center(
                                  child: Icon(
                                    Icons.block_flipped,
                                    color: isSel ? Colors.white : Colors.white54,
                                    size: isSel ? 24 : 18,
                                  ),
                                ),
                              ),
                            );
                          }

                          final meta = kAvailableTransitions[index - 1];
                          final bool isSel = selectedType == meta.type;

                          return GestureDetector(
                            onTap: () {
                              setModalState(() {
                                selectedType = meta.type;
                                clip.transition = TransitionInfo(
                                  type: selectedType,
                                  durationSec: selectedDuration,
                                );
                                _activeTransitionType = selectedType;
                              });
                              // Immediately restart loop to preview the selected transition!
                              _seekTimeline(loopStart, syncScroll: false);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              width: isSel ? 66 : 52,
                              height: isSel ? 66 : 52,
                              margin: const EdgeInsets.symmetric(horizontal: 6),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: meta.gradientColors,
                                ),
                                border: Border.all(
                                  color: isSel ? Colors.white : Colors.transparent,
                                  width: isSel ? 3.5 : 0.0,
                                ),
                                boxShadow: isSel
                                    ? [
                                        BoxShadow(
                                          color: meta.gradientColors.first.withOpacity(0.55),
                                          blurRadius: 10,
                                          spreadRadius: 2,
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Center(
                                child: Icon(
                                  meta.icon,
                                  color: Colors.white,
                                  size: isSel ? 26 : 20,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Transition Name
                    Text(
                      selectedType == TransitionType.none ? 'None' : activeMeta.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.3,
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Draggable Duration Slider & Quick Presets (when transition is active)
                    if (selectedType != TransitionType.none) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Row(
                          children: [
                            Text(
                              '${selectedDuration.toStringAsFixed(2)}s',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Expanded(
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  activeTrackColor: Colors.white,
                                  inactiveTrackColor: Colors.white24,
                                  thumbColor: Colors.white,
                                  trackHeight: 3.0,
                                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7.0),
                                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 14.0),
                                ),
                                child: Slider(
                                  value: selectedDuration.clamp(0.1, maxDuration),
                                  min: 0.1,
                                  max: maxDuration,
                                  onChanged: (val) {
                                    setModalState(() {
                                      selectedDuration = double.parse(val.toStringAsFixed(2));
                                      clip.transition = TransitionInfo(
                                        type: selectedType,
                                        durationSec: selectedDuration,
                                      );
                                    });
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else
                      const SizedBox(height: 28),

                    const SizedBox(height: 8),

                    // Bottom Action Row: Apply to All & Done
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              isConfirmed = true;
                              loopTimer?.cancel();
                              _pushUndoState();
                              setState(() {
                                for (int i = 1; i < _videoClips.length; i++) {
                                  if (selectedType == TransitionType.none) {
                                    _videoClips[i].transition = null;
                                  } else {
                                    final double maxAllowedForClip = math.min(
                                      _videoClips[i - 1].timelineDuration.inMilliseconds / 1000.0,
                                      _videoClips[i].timelineDuration.inMilliseconds / 1000.0,
                                    ) * 0.8;
                                    final double dur = math.min(selectedDuration, maxAllowedForClip);
                                    _videoClips[i].transition = TransitionInfo(
                                      type: selectedType,
                                      durationSec: dur,
                                    );
                                  }
                                }
                              });
                              _notifyRenderManager();
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Applied ${selectedType.name.toUpperCase()} to all transitions'),
                                  backgroundColor: const Color(0xFF2C2C2E),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                              Navigator.pop(context);
                            },
                            child: const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                              child: Text(
                                'Apply to all',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () {
                              isConfirmed = true;
                              loopTimer?.cancel();
                              _pushUndoState();
                              setState(() {
                                if (selectedType == TransitionType.none) {
                                  clip.transition = null;
                                } else {
                                  clip.transition = TransitionInfo(
                                    type: selectedType,
                                    durationSec: selectedDuration,
                                  );
                                }
                              });
                              _notifyRenderManager();
                              Navigator.pop(context);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 10),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(24),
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
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      loopTimer?.cancel();
      if (!isConfirmed) {
        setState(() {
          clip.transition = initialTransition;
          _activeTransitionType = initialTransition?.type;
        });
      }
    });
  }

  IconData _getTransitionIcon(TransitionType type) {
    switch (type) {
      case TransitionType.warp:
        return Icons.arrow_forward_rounded;
      case TransitionType.spin:
        return Icons.sync_rounded;
      case TransitionType.zoom:
      case TransitionType.zoomIn:
        return Icons.all_out_rounded;
      case TransitionType.zoomOut:
        return Icons.zoom_out_map_rounded;
      case TransitionType.blur:
        return Icons.blur_on_rounded;
      case TransitionType.fade:
      case TransitionType.crossFade:
        return Icons.opacity_rounded;
      case TransitionType.slide:
      case TransitionType.slideLeft:
        return Icons.swap_horiz_rounded;
      case TransitionType.slideRight:
        return Icons.arrow_forward_rounded;
      case TransitionType.slideUp:
        return Icons.arrow_upward_rounded;
      case TransitionType.slideDown:
        return Icons.arrow_downward_rounded;
      case TransitionType.wipe:
        return Icons.cleaning_services_rounded;
      case TransitionType.glitch:
        return Icons.electric_bolt_rounded;
      case TransitionType.dissolve:
        return Icons.auto_awesome_rounded;
      case TransitionType.fadeToBlack:
        return Icons.brightness_3_rounded;
      case TransitionType.fadeToWhite:
        return Icons.wb_sunny_rounded;
      case TransitionType.flash:
        return Icons.flash_on_rounded;
      case TransitionType.push:
        return Icons.exit_to_app_rounded;
      case TransitionType.circleReveal:
        return Icons.motion_photos_on_rounded;
      case TransitionType.none:
      default:
        return Icons.block;
    }
  }

  Widget _buildMidAddSeparator(int insertIndex) {
    if (insertIndex < 0 || insertIndex > _videoClips.length) {
      return const SizedBox(width: 8);
    }
    final bool isEndBoundary = insertIndex == _videoClips.length;
    final bool isStartBoundary = insertIndex == 0;
    final clip = isEndBoundary ? null : _videoClips[insertIndex];
    final transition = clip?.transition;
    final bool hasTransition = insertIndex > 0 && transition != null && transition.type != TransitionType.none;

    final meta = hasTransition
        ? kAvailableTransitions.firstWhere(
            (m) => m.type == transition.type,
            orElse: () => const TransitionEffectMeta(
              type: TransitionType.none,
              name: 'None',
              icon: Icons.block,
              gradientColors: [Color(0xFF8A2387), Color(0xFFE94057)],
            ),
          )
        : null;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (_isPlaying) _pausePlayback();
        if (isStartBoundary || isEndBoundary) {
          _insertVideoClipAt(insertIndex);
        } else {
          _openTransitionPanel(insertIndex);
        }
      },
      child: Container(
        height: 48,
        width: 32,
        alignment: Alignment.center,
        child: Container(
          width: hasTransition ? 26 : 22,
          height: hasTransition ? 26 : 22,
          decoration: BoxDecoration(
            shape: hasTransition ? BoxShape.circle : BoxShape.rectangle,
            gradient: hasTransition
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: meta!.gradientColors,
                  )
                : null,
            color: hasTransition ? null : Colors.white,
            borderRadius: hasTransition ? null : BorderRadius.circular(6),
            border: hasTransition ? Border.all(color: Colors.white, width: 1.5) : null,
            boxShadow: hasTransition
                ? [
                    BoxShadow(
                      color: meta!.gradientColors.first.withOpacity(0.5),
                      blurRadius: 6,
                      spreadRadius: 1,
                    ),
                  ]
                : null,
          ),
          child: Center(
            child: (isStartBoundary || isEndBoundary)
                ? const Icon(
                    Icons.add,
                    color: Colors.black,
                    size: 14,
                  )
                : hasTransition
                    ? Icon(
                        meta!.icon,
                        color: Colors.white,
                        size: 13,
                      )
                    : Container(
                        width: 2,
                        height: 10,
                        decoration: BoxDecoration(
                          color: Colors.black,
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
          ),
        ),
      ),
    );
  }

  Widget _buildVideoTrackRow() {
    const double leadWidth = 18.0;
    const double visualHandleWidth = 18.0;
    const double touchAreaWidth = 36.0;
    const minimumClipDuration = Duration(milliseconds: 500);

    final List<Widget> rowItems = [
      const SizedBox(width: leadWidth),
    ];
    final int clipCount = _videoClips.length;
    double clipAccumulatedLeft = leadWidth;
    double selectedClipLeft = leadWidth;
    double selectedClipWidth = 0.0;
    VideoClip? selectedClip;
    double selectedClipHandleWidth = 16.0;

    // Find the index of the selected clip, if any
    final int selectedIndex = _videoClips.indexWhere((c) => c.id == _selectedVideoClipId);

    // 2. Add all video clips sequentially adjacent to each other
    for (int i = 0; i < clipCount; i++) {
      final clip = _videoClips[i];
      final bool isSelected = _selectedVideoClipId == clip.id;
      final double width = (clip.timelineDuration.inMilliseconds / 1000.0) * _pixelsPerSecond;
      final double handleWidth = (width / 2).clamp(10.0, 16.0);

      if (isSelected) {
        selectedClipLeft = clipAccumulatedLeft;
        selectedClipWidth = width;
        selectedClip = clip;
        selectedClipHandleWidth = handleWidth;
      }

      final Widget clipCard = Container(
        height: 48,
        width: width,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: Colors.white12,
            width: 1.5,
          ),
          color: Colors.white.withOpacity(0.06),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: OverflowBox(
            alignment: Alignment.centerLeft,
            maxWidth: double.infinity,
            child: Row(
              children: List.generate(((clip.timelineDuration.inMilliseconds / 1000.0) / 0.8).ceil(), (index) {
                return Container(
                  width: 60,
                  height: 48,
                  margin: const EdgeInsets.symmetric(horizontal: 0.5),
                  color: Colors.white.withOpacity(0.04),
                  child: clip.thumbnailBytes != null
                      ? (clip.colorFilter != null
                          ? ColorFiltered(
                              colorFilter: clip.colorFilter!,
                              child: Image.memory(clip.thumbnailBytes!, width: 60, height: 48, fit: BoxFit.cover),
                            )
                          : Image.memory(clip.thumbnailBytes!, width: 60, height: 48, fit: BoxFit.cover))
                      : const Icon(Icons.video_file_outlined, color: Colors.white24, size: 16),
                );
              }),
            ),
          ),
        ),
      );

      rowItems.add(
        GestureDetector(
          onTap: () {
            if (_isPlaying) _pausePlayback();
            setState(() {
              _selectedVideoClipId = clip.id;
              _selectedAudioClipId = null;
              _selectedTextClipId = null;
              _isVideoSelected = true;
              _isFitMode = clip.isFitMode;
            });
          },
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              clipCard,

              Positioned(
                left: 6.0,
                top: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.55),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '${(clip.timelineDuration.inMilliseconds / 1000.0).toStringAsFixed(1).replaceFirst(RegExp(r"\.0$"), "")}s',
                    style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      clipAccumulatedLeft += width;
    }

    final List<Widget> overlayWidgets = [];
    
    if (selectedClip != null && !_isPlaying) {
      final targetClip = selectedClip;
      final double containerLeft = selectedClipLeft - visualHandleWidth;
      final double containerWidth = selectedClipWidth + (2 * visualHandleWidth);

      overlayWidgets.add(
        Positioned(
          left: containerLeft,
          width: containerWidth,
          top: 0,
          bottom: 0,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Top border connecting left handle to right handle across the clip
              Positioned(
                left: visualHandleWidth,
                right: visualHandleWidth,
                top: 0,
                height: 2.5,
                child: Container(color: const Color(0xFFFFD60A)),
              ),

              // Bottom border connecting left handle to right handle across the clip
              Positioned(
                left: visualHandleWidth,
                right: visualHandleWidth,
                bottom: 0,
                height: 2.5,
                child: Container(color: const Color(0xFFFFD60A)),
              ),

              // Left Trim Handle (Start) - Positioned to the left of the clip (outside)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (_) {
                    _pushUndoState();
                    setState(() {
                      _isDraggingTrimHandle = true;
                    });
                    if (_isPlaying) _pausePlayback();
                  },
                  onHorizontalDragEnd: (_) {
                    setState(() {
                      _isDraggingTrimHandle = false;
                      _validateAllTransitions();
                    });
                    _videoController?.seekTo(targetClip.trimStart);
                    _notifyRenderManager(immediate: true);
                  },
                  onHorizontalDragCancel: () {
                    setState(() {
                      _isDraggingTrimHandle = false;
                    });
                  },
                  onHorizontalDragUpdate: (details) {
                    final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0 * targetClip.speed;
                    final double maxTrimStart = (targetClip.trimEnd - minimumClipDuration).inMilliseconds.toDouble();
                    final double newTrimStartMs = (targetClip.trimStart.inMilliseconds + deltaMs).clamp(0.0, maxTrimStart > 0 ? maxTrimStart : 0.0);
                    
                    final newTrimStart = Duration(milliseconds: newTrimStartMs.round());
                    setState(() {
                      targetClip.trimStart = newTrimStart;
                      _totalTime = _formatDuration(_totalDuration);
                    });

                    // Throttled real-time seek (every ~35ms)
                    final now = DateTime.now();
                    if (_lastTrimSeekTime == null || now.difference(_lastTrimSeekTime!).inMilliseconds >= 35) {
                      _lastTrimSeekTime = now;
                      _videoController?.seekTo(newTrimStart);
                    }
                  },
                  child: Container(
                    width: (visualHandleWidth + selectedClipWidth / 2).clamp(visualHandleWidth, touchAreaWidth),
                    height: double.infinity,
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: visualHandleWidth,
                      height: double.infinity,
                      decoration: const BoxDecoration(
                        color: Color(0xFFFFD60A),
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(5),
                          bottomLeft: Radius.circular(5),
                        ),
                      ),
                      child: const Center(
                        child: Icon(Icons.chevron_left_rounded, color: Colors.black, size: 16),
                      ),
                    ),
                  ),
                ),
              ),

              // Right Trim Handle (End) - Positioned to the right of the clip (outside)
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (_) {
                    _pushUndoState();
                    setState(() {
                      _isDraggingTrimHandle = true;
                    });
                    if (_isPlaying) _pausePlayback();
                  },
                  onHorizontalDragEnd: (_) {
                    setState(() {
                      _isDraggingTrimHandle = false;
                      _validateAllTransitions();
                    });
                    _videoController?.seekTo(targetClip.trimStart);
                    _notifyRenderManager(immediate: true);
                  },
                  onHorizontalDragCancel: () {
                    setState(() {
                      _isDraggingTrimHandle = false;
                    });
                  },
                  onHorizontalDragUpdate: (details) {
                    final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0 * targetClip.speed;
                    final double minTrimEnd = (targetClip.trimStart + minimumClipDuration).inMilliseconds.toDouble();
                    final double maxTrimEnd = targetClip.sourceDuration.inMilliseconds.toDouble();
                    final double newTrimEndMs = (targetClip.trimEnd.inMilliseconds + deltaMs).clamp(minTrimEnd, maxTrimEnd);
                    
                    final newTrimEnd = Duration(milliseconds: newTrimEndMs.round());
                    setState(() {
                      targetClip.trimEnd = newTrimEnd;
                      _totalTime = _formatDuration(_totalDuration);
                    });

                    // Throttled real-time seek (every ~35ms)
                    final now = DateTime.now();
                    if (_lastTrimSeekTime == null || now.difference(_lastTrimSeekTime!).inMilliseconds >= 35) {
                      _lastTrimSeekTime = now;
                      _videoController?.seekTo(newTrimEnd);
                    }
                  },
                  child: Container(
                    width: (visualHandleWidth + selectedClipWidth / 2).clamp(visualHandleWidth, touchAreaWidth),
                    height: double.infinity,
                    alignment: Alignment.centerRight,
                    child: Container(
                      width: visualHandleWidth,
                      height: double.infinity,
                      decoration: const BoxDecoration(
                        color: Color(0xFFFFD60A),
                        borderRadius: BorderRadius.only(
                          topRight: Radius.circular(5),
                          bottomRight: Radius.circular(5),
                        ),
                      ),
                      child: const Center(
                        child: Icon(Icons.chevron_right_rounded, color: Colors.black, size: 16),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    
    double currentLeft = leadWidth;
    for (int i = 0; i <= clipCount; i++) {
      bool shouldShow = true;
      double separatorLeft = currentLeft - 16.0;

      if (selectedIndex != -1) {
        if (i == selectedIndex || i == selectedIndex + 1) {
          shouldShow = false;
        }
      }

      if (shouldShow) {
        overlayWidgets.add(
          Positioned(
            left: separatorLeft,
            top: 0,
            bottom: 0,
            child: _buildMidAddSeparator(i),
          ),
        );
      }

      if (i < clipCount) {
        final clip = _videoClips[i];
        final double width = (clip.timelineDuration.inMilliseconds / 1000.0) * _pixelsPerSecond;
        currentLeft += width;
      }
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Row(children: rowItems),
        ...overlayWidgets,
      ],
    );
  }

  Widget _buildAudioTrackLayer(AudioClip clip, int index) {
    final bool isSelected = _selectedAudioClipId == clip.id && !_isPlaying;
    final double timelineWidth = (_totalDuration.inMilliseconds / 1000.0) * _pixelsPerSecond;
    final double left = (clip.startTime.inMilliseconds / 1000.0) * _pixelsPerSecond;
    final double maxAvailSec = ((_totalDuration - clip.startTime).inMilliseconds / 1000.0).clamp(0.0, double.infinity);
    final double clipDurSec = (clip.duration.inMilliseconds / 1000.0).clamp(0.0, maxAvailSec);
    final double width = clipDurSec * _pixelsPerSecond;
    const double handleWidth = 14.0;

    final Color trackBgColor = (clip.isVoiceover || clip.audioName.startsWith('Voiceover'))
        ? const Color(0xFFD000C5)
        : const Color(0xFF5E17EB);

    final Widget innerAudioContent = Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          Icon(
            clip.isDownloading ? Icons.cloud_download_outlined : Icons.music_note_rounded,
            color: Colors.white,
            size: 14,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              clip.audioName,
              style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold, overflow: TextOverflow.ellipsis),
            ),
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(left: 18.0),
      child: Container(
        height: 32,
        width: timelineWidth,
        decoration: BoxDecoration(
          color: const Color(0xFF202126),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (!isSelected)
              Positioned(
                left: left,
                width: width,
                height: 32,
                child: GestureDetector(
                  onTap: () {
                    if (_isPlaying) _pausePlayback();
                    setState(() {
                      _selectedAudioClipId = clip.id;
                      _selectedVideoClipId = null;
                      _selectedTextClipId = null;
                      _isVideoSelected = false;
                    });
                  },
                  child: Container(
                    decoration: BoxDecoration(
                      color: trackBgColor.withOpacity(0.4),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: trackBgColor.withOpacity(0.7), width: 1.0),
                    ),
                    child: innerAudioContent,
                  ),
                ),
              )
            else
              Positioned(
                left: left - handleWidth,
                width: width + (2 * handleWidth),
                height: 32,
                child: Row(
                  children: [
                    // Left Handle (Outside on the left)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragStart: (_) => _pushUndoState(),
                      onHorizontalDragEnd: (_) => _notifyRenderManager(immediate: true),
                      onHorizontalDragUpdate: (details) {
                        final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0;
                        final double maxShiftRight = clip.duration.inMilliseconds - 1000.0;
                        final double maxShiftLeft = clip.startTime.inMilliseconds.toDouble();
                        final double effectiveDelta = deltaMs.clamp(-maxShiftLeft, maxShiftRight);
                        
                        final double newStartTimeMs = (clip.startTime.inMilliseconds + effectiveDelta).clamp(0.0, _totalDuration.inMilliseconds.toDouble());
                        final double newDurationMs = (clip.duration.inMilliseconds - effectiveDelta).clamp(1000.0, clip.sourceDuration.inMilliseconds.toDouble());
                        final double newTrimStartMs = (clip.trimStart.inMilliseconds + effectiveDelta).clamp(0.0, clip.sourceDuration.inMilliseconds - 1000.0);

                        setState(() {
                          clip.startTime = Duration(milliseconds: newStartTimeMs.round());
                          clip.duration = Duration(milliseconds: newDurationMs.round());
                          clip.trimStart = Duration(milliseconds: newTrimStartMs.round());
                        });
                        _syncAudioTracks();
                      },
                      child: Container(
                        width: handleWidth,
                        height: double.infinity,
                        decoration: const BoxDecoration(
                          color: Color(0xFFFFD60A),
                          borderRadius: BorderRadius.only(
                            topLeft: Radius.circular(6),
                            bottomLeft: Radius.circular(6),
                          ),
                        ),
                        child: Center(
                          child: Container(
                            width: 2.5,
                            height: 14.0,
                            decoration: BoxDecoration(
                              color: Colors.black,
                              borderRadius: BorderRadius.circular(1.25),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Middle Content with Top & Bottom Highlight Borders
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragStart: (_) => _pushUndoState(),
                        onHorizontalDragEnd: (_) => _notifyRenderManager(immediate: true),
                        onHorizontalDragUpdate: (details) {
                          final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0;
                          final double maxStart = (_totalDuration.inMilliseconds - clip.duration.inMilliseconds).toDouble().clamp(0.0, double.infinity);
                          final newStartMs = (clip.startTime.inMilliseconds + deltaMs).clamp(0.0, maxStart);
                          setState(() {
                            clip.startTime = Duration(milliseconds: newStartMs.round());
                          });
                          _syncAudioTracks();
                        },
                        child: Container(
                          height: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          decoration: BoxDecoration(
                            color: trackBgColor.withOpacity(0.85),
                            border: const Border(
                              top: BorderSide(color: Color(0xFFFFD60A), width: 2.5),
                              bottom: BorderSide(color: Color(0xFFFFD60A), width: 2.5),
                            ),
                          ),
                          alignment: Alignment.centerLeft,
                          child: Row(
                            children: [
                              Icon(
                                clip.isDownloading ? Icons.cloud_download_outlined : Icons.music_note_rounded,
                                color: Colors.white,
                                size: 14,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  clip.audioName,
                                  style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold, overflow: TextOverflow.ellipsis),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Right Handle (Outside on the right)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragStart: (_) => _pushUndoState(),
                      onHorizontalDragEnd: (_) => _notifyRenderManager(immediate: true),
                      onHorizontalDragUpdate: (details) {
                        final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0;
                        final double maxEndMs = (_totalDuration - clip.startTime).inMilliseconds.toDouble();
                        final double maxSourceMs = (clip.sourceDuration > Duration.zero && clip.sourceDuration > clip.trimStart)
                            ? (clip.sourceDuration - clip.trimStart).inMilliseconds.toDouble()
                            : maxEndMs;
                        final double limitMs = maxEndMs < maxSourceMs ? maxEndMs : maxSourceMs;
                        final double newDurationMs = (clip.duration.inMilliseconds + deltaMs).clamp(1000.0, limitMs > 1000.0 ? limitMs : 1000.0);
                        setState(() {
                          clip.duration = Duration(milliseconds: newDurationMs.round());
                        });
                        _syncAudioTracks();
                      },
                      child: Container(
                        width: handleWidth,
                        height: double.infinity,
                        decoration: const BoxDecoration(
                          color: Color(0xFFFFD60A),
                          borderRadius: BorderRadius.only(
                            topRight: Radius.circular(6),
                            bottomRight: Radius.circular(6),
                          ),
                        ),
                        child: const Center(
                          child: Icon(Icons.chevron_right_rounded, color: Colors.black, size: 16),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextTrackLayer(TextClip clip, int index) {
    final bool isSelected = _selectedTextClipId == clip.id && !_isPlaying;
    final double timelineWidth = (_totalDuration.inMilliseconds / 1000.0) * _pixelsPerSecond;
    final double left = (clip.startTime.inMilliseconds / 1000.0) * _pixelsPerSecond;
    final double maxAvailSec = ((_totalDuration - clip.startTime).inMilliseconds / 1000.0).clamp(0.0, double.infinity);
    final double clipDurSec = (clip.duration.inMilliseconds / 1000.0).clamp(0.0, maxAvailSec);
    final double width = clipDurSec * _pixelsPerSecond;
    const double handleWidth = 14.0;

    const Color trackBgColor = Color(0xFF007AFF);

    final Widget innerTextContent = Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          const Icon(Icons.text_fields_rounded, color: Color(0xFF90CAFF), size: 14),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Text: "${clip.text}"',
              style: const TextStyle(color: Color(0xFF90CAFF), fontSize: 9.5, fontWeight: FontWeight.bold, overflow: TextOverflow.ellipsis),
            ),
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(left: 18.0),
      child: Container(
        height: 32,
        width: timelineWidth,
        decoration: BoxDecoration(
        color: const Color(0xFF202126),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (!isSelected)
            Positioned(
              left: left,
              width: width,
              height: 32,
              child: GestureDetector(
                onTap: () {
                  if (_isPlaying) _pausePlayback();
                  setState(() {
                    _selectedTextClipId = clip.id;
                    _selectedVideoClipId = null;
                    _selectedAudioClipId = null;
                    _isVideoSelected = false;
                  });
                },
                child: Container(
                  decoration: BoxDecoration(
                    color: trackBgColor.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: trackBgColor.withOpacity(0.5), width: 1.0),
                  ),
                  child: innerTextContent,
                ),
              ),
            )
          else
            Positioned(
              left: left - handleWidth,
              width: width + (2 * handleWidth),
              height: 32,
              child: Row(
                children: [
                  // Left Handle (Outside on the left)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: (_) => _pushUndoState(),
                    onHorizontalDragEnd: (_) => _notifyRenderManager(immediate: true),
                    onHorizontalDragUpdate: (details) {
                      final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0;
                      final double maxShiftRight = clip.duration.inMilliseconds - 500.0;
                      final double maxShiftLeft = clip.startTime.inMilliseconds.toDouble();
                      final double effectiveDelta = deltaMs.clamp(-maxShiftLeft, maxShiftRight);

                      final double newStartTimeMs = (clip.startTime.inMilliseconds + effectiveDelta).clamp(0.0, _totalDuration.inMilliseconds.toDouble());
                      final double newDurationMs = (clip.duration.inMilliseconds - effectiveDelta).clamp(500.0, _totalDuration.inMilliseconds.toDouble());

                      setState(() {
                        clip.startTime = Duration(milliseconds: newStartTimeMs.round());
                        clip.duration = Duration(milliseconds: newDurationMs.round());
                      });
                    },
                    child: Container(
                      width: handleWidth,
                      height: double.infinity,
                      decoration: const BoxDecoration(
                        color: Color(0xFFFFD60A),
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(6),
                          bottomLeft: Radius.circular(6),
                        ),
                      ),
                      child: Center(
                        child: Container(
                          width: 2.5,
                          height: 14.0,
                          decoration: BoxDecoration(
                            color: Colors.black,
                            borderRadius: BorderRadius.circular(1.25),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Middle Content with Top & Bottom Highlight Borders
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragStart: (_) => _pushUndoState(),
                      onHorizontalDragEnd: (_) => _notifyRenderManager(immediate: true),
                      onHorizontalDragUpdate: (details) {
                        final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0;
                        final double maxStart = (_totalDuration.inMilliseconds - clip.duration.inMilliseconds).toDouble().clamp(0.0, double.infinity);
                        final newStartMs = (clip.startTime.inMilliseconds + deltaMs).clamp(0.0, maxStart);
                        setState(() {
                          clip.startTime = Duration(milliseconds: newStartMs.round());
                        });
                      },
                      child: Container(
                        height: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          color: trackBgColor.withOpacity(0.35),
                          border: const Border(
                            top: BorderSide(color: Color(0xFFFFD60A), width: 2.5),
                            bottom: BorderSide(color: Color(0xFFFFD60A), width: 2.5),
                          ),
                        ),
                        alignment: Alignment.centerLeft,
                        child: Row(
                          children: [
                            const Icon(Icons.text_fields_rounded, color: Color(0xFF90CAFF), size: 14),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Text: "${clip.text}"',
                                style: const TextStyle(color: Color(0xFF90CAFF), fontSize: 9.5, fontWeight: FontWeight.bold, overflow: TextOverflow.ellipsis),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Right Handle (Outside on the right)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: (_) => _pushUndoState(),
                    onHorizontalDragEnd: (_) => _notifyRenderManager(immediate: true),
                    onHorizontalDragUpdate: (details) {
                      final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0;
                      final double maxEndMs = (_totalDuration - clip.startTime).inMilliseconds.toDouble();
                      final double newDurationMs = (clip.duration.inMilliseconds + deltaMs).clamp(500.0, maxEndMs > 500.0 ? maxEndMs : 500.0);
                      setState(() {
                        clip.duration = Duration(milliseconds: newDurationMs.round());
                      });
                    },
                    child: Container(
                      width: handleWidth,
                      height: double.infinity,
                      decoration: const BoxDecoration(
                        color: Color(0xFFFFD60A),
                        borderRadius: BorderRadius.only(
                          topRight: Radius.circular(6),
                          bottomRight: Radius.circular(6),
                        ),
                      ),
                      child: const Center(
                        child: Icon(Icons.chevron_right_rounded, color: Colors.black, size: 16),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
  }
}
