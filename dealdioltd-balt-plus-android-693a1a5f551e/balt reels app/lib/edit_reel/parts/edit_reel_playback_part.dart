part of '../../edit_reel_screen.dart';

extension EditReelPlaybackPart on _EditReelScreenState {
  Future<void> _initializeVideo() async {
    if (_isVideoInitializing) return;
    _isVideoInitializing = true;

    String? firstMediaPath = widget.mediaPath;
    String? firstMockUrl = widget.mockUrl;
    bool firstIsVideo = widget.isVideo;

    if (_videoClips.isNotEmpty) {
      firstMediaPath = _videoClips.first.mediaPath ?? firstMediaPath;
      firstMockUrl = _videoClips.first.mockUrl ?? firstMockUrl;
      firstIsVideo = _videoClips.first.isVideo;
    }

    if (!firstIsVideo && _videoClips.isNotEmpty) {
      _currentPlayingVideoClip = _videoClips.first;
      _selectedVideoClipId = _videoClips.first.id;
      for (final clip in _videoClips) {
        if (clip.thumbnailBytes == null && clip.mediaPath != null) {
          if (clip.isVideo && !clip.mediaPath!.startsWith('http')) {
            _generateThumbnail(clip.mediaPath!).then((bytes) {
              if (bytes != null && mounted) {
                setState(() {
                  clip.thumbnailBytes = bytes;
                });
              }
            });
          } else if (File(clip.mediaPath!).existsSync()) {
            try {
              clip.thumbnailBytes = File(clip.mediaPath!).readAsBytesSync();
            } catch (_) {}
          }
        }
      }
      _isVideoInitializing = false;
      setState(() {
        _isInitialized = true;
        _totalTime = _formatDuration(_totalDuration);
        _clampAllTracksToReelDuration();
        _isPlaying = true;
      });
      _startPlaybackTicker();
      _syncAudioTracks();
      _notifyRenderManager(immediate: true);
      return;
    }

    _videoController = _createVideoController(mediaPath: firstMediaPath, mockUrl: firstMockUrl);

    if (_videoController != null) {
      try {
        await _videoController!.initialize();
        _videoController!.setLooping(false);
        _videoController!.addListener(_videoListener);

        if (_videoClips.isEmpty) {
          final clip = VideoClip(
            id: 'clip_${DateTime.now().millisecondsSinceEpoch}',
            mediaPath: firstMediaPath,
            mockUrl: firstMockUrl,
            thumbnailBytes: widget.thumbnailBytes,
            sourceDuration: _videoController!.value.duration,
            trimStart: Duration.zero,
            trimEnd: _videoController!.value.duration,
            filterName: (widget.initialFilterName != 'Normal' && widget.initialFilterName != 'No effect')
                ? widget.initialFilterName
                : null,
            colorFilter: _getFilterByName(widget.initialFilterName),
            isVideo: true,
          );
          _videoClips.add(clip);
          _selectedVideoClipId = clip.id;
          _currentPlayingVideoClip = clip;

          if (clip.thumbnailBytes == null && clip.mediaPath != null && !clip.mediaPath!.startsWith('http')) {
            _generateThumbnail(clip.mediaPath!).then((bytes) {
              if (bytes != null) {
                setState(() {
                  clip.thumbnailBytes = bytes;
                });
              }
            });
          }
        } else {
          _currentPlayingVideoClip = _videoClips.first;
          for (final clip in _videoClips) {
            if (clip.thumbnailBytes == null && clip.mediaPath != null) {
              if (clip.isVideo && !clip.mediaPath!.startsWith('http')) {
                _generateThumbnail(clip.mediaPath!).then((bytes) {
                  if (bytes != null && mounted) {
                    setState(() {
                      clip.thumbnailBytes = bytes;
                    });
                  }
                });
              } else if (File(clip.mediaPath!).existsSync()) {
                try {
                  clip.thumbnailBytes = File(clip.mediaPath!).readAsBytesSync();
                } catch (_) {}
              }
            }
          }
        }

        for (final ac in _audioClips) {
          _setupAudioClipPlayer(ac);
          if (ac.duration <= Duration.zero) {
            ac.duration = _totalDuration > Duration.zero ? _totalDuration : const Duration(seconds: 15);
          }
        }

        setState(() {
          _isInitialized = true;
          _totalTime = _formatDuration(_totalDuration);
          _clampAllTracksToReelDuration();
          _isPlaying = true;
        });
        await _videoController!.play();
        _startPlaybackTicker();
        _syncAudioTracks();
        _notifyRenderManager(immediate: true);
      } catch (e) {
        print('Error initializing edit video: $e');
      } finally {
        _isVideoInitializing = false;
      }
    } else {
      _isVideoInitializing = false;
    }
  }

  Map<String, dynamic> _getActiveClipAt(Duration time) {
    if (_videoClips.isEmpty) return {'clip': null, 'clipStart': Duration.zero};
    Duration accumulated = Duration.zero;
    for (final clip in _videoClips) {
      final clipEnd = accumulated + clip.timelineDuration;
      if (time >= accumulated && time < clipEnd) {
        return {'clip': clip, 'clipStart': accumulated};
      }
      accumulated = clipEnd;
    }
    return {'clip': _videoClips.last, 'clipStart': accumulated - _videoClips.last.timelineDuration};
  }

  void _clampAllTracksToReelDuration() {
    if (_totalDuration <= Duration.zero) return;
    for (final clip in _audioClips) {
      if (clip.startTime >= _totalDuration) {
        clip.startTime = Duration.zero;
      }
      final maxDur = _totalDuration - clip.startTime;
      if (clip.duration > maxDur && maxDur > Duration.zero) {
        clip.duration = maxDur;
      }
    }
    for (final clip in _textClips) {
      if (clip.startTime >= _totalDuration) {
        clip.startTime = Duration.zero;
      }
      final maxDur = _totalDuration - clip.startTime;
      if (clip.duration > maxDur && maxDur > Duration.zero) {
        clip.duration = maxDur;
      }
    }
  }

  void _videoListener() {
    if (_isDisposed ||
        !_isPlaying ||
        _videoController == null ||
        !_videoController!.value.isInitialized ||
        _isScrubbing ||
        _isVideoInitializing ||
        _isSeekingVideo) return;

    if (_playbackTicker == null || !_playbackTicker!.isActive) {
      _startPlaybackTicker();
    }

    final active = _getActiveClipAt(_playheadTime);
    final VideoClip? clip = active['clip'];
    if (clip == null || !clip.isVideo) {
      if (_videoController!.value.isPlaying) {
        _videoController!.pause().catchError((_) {});
      }
      return;
    }

    final int currentSourceMs = _videoController!.value.position.inMilliseconds;
    final int trimEndMs = clip.trimEnd.inMilliseconds;

    if (currentSourceMs >= trimEndMs) {
      if (_videoClips.length == 1) {
        _videoController!.seekTo(clip.trimStart).catchError((_) {});
        _playheadTime = Duration.zero;
        _currentTime = _formatDuration(_playheadTime);
        _syncTimelineScrollPosition();
      }
    }

    if (_isPlaying && !_videoController!.value.isPlaying && !_videoController!.value.isBuffering && currentSourceMs < trimEndMs - 100) {
      _videoController!.play().catchError((_) {});
    }
  }

  void _syncTimelineScrollPosition() {
    if (!_isScrubbing && _timelineScrollController.hasClients) {
      final double targetOffset = (_playheadTime.inMilliseconds / 1000.0) * _pixelsPerSecond;
      _isProgrammaticScroll = true;
      _timelineScrollController.jumpTo(targetOffset);
      _isProgrammaticScroll = false;
    }
  }

  void _onTimelineScroll() {
    if (!_timelineScrollController.hasClients || _isProgrammaticScroll) return;

    if (_isPlaying) {
      _pausePlayback();
    }

    final double offset = _timelineScrollController.offset;
    final double maxSec = _totalDuration.inMilliseconds / 1000.0;
    final double targetSec = (offset / _pixelsPerSecond).clamp(0.0, maxSec);
    final int targetMs = (targetSec * 1000.0).round();
    _seekTimeline(Duration(milliseconds: targetMs), syncScroll: false);
  }

  bool _isControllerForClip(VideoPlayerController? controller, VideoClip? clip) {
    if (controller == null || clip == null || !clip.isVideo) return false;
    final String? currentDataSource = controller.dataSource;
    if (currentDataSource == null || currentDataSource.isEmpty) return false;
    if (clip.mediaPath != null && clip.mediaPath!.isNotEmpty) {
      if (currentDataSource == clip.mediaPath || currentDataSource == 'file://${clip.mediaPath}') {
        return true;
      }
      final parsedUri = Uri.tryParse(currentDataSource);
      if (parsedUri != null && parsedUri.scheme == 'file') {
        try {
          if (parsedUri.toFilePath() == clip.mediaPath) return true;
        } catch (_) {}
      }
    }
    if (clip.mockUrl != null && clip.mockUrl!.isNotEmpty && currentDataSource == clip.mockUrl) {
      return true;
    }
    return false;
  }

  void _prepareUpcomingVideoForImageClip(VideoClip imageClip) {
    final int idx = _videoClips.indexOf(imageClip);
    if (idx == -1) return;
    VideoClip? nextVideoClip;
    for (int i = idx + 1; i < _videoClips.length; i++) {
      if (_videoClips[i].isVideo) {
        nextVideoClip = _videoClips[i];
        break;
      }
    }
    if (nextVideoClip == null) return;

    if (_isControllerForClip(_videoController, nextVideoClip) && _videoController!.value.isInitialized) {
      _videoController!.setVolume(nextVideoClip.volume * (_isMuted ? 0.0 : 1.0));
      _videoController!.setPlaybackSpeed(nextVideoClip.speed);
      if ((_videoController!.value.position.inMilliseconds - nextVideoClip.trimStart.inMilliseconds).abs() > 50) {
        _videoController!.seekTo(nextVideoClip.trimStart).catchError((_) {});
      }
    } else {
      _preloadNextVideoClip(nextVideoClip);
    }
  }

  Future<void> _preloadNextVideoClip(VideoClip clip) async {
    if (_preloadedVideoClipId == clip.id || _isPreloadingNextVideo || _isDisposed) return;
    // If current clip is an image and _videoController already holds this upcoming video clip, just seek _videoController to trimStart!
    if (!(_currentPlayingVideoClip?.isVideo ?? true) &&
        _isControllerForClip(_videoController, clip) &&
        _videoController!.value.isInitialized) {
      _videoController!.setVolume(clip.volume * (_isMuted ? 0.0 : 1.0));
      _videoController!.setPlaybackSpeed(clip.speed);
      if ((_videoController!.value.position.inMilliseconds - clip.trimStart.inMilliseconds).abs() > 50) {
        _videoController!.seekTo(clip.trimStart).catchError((_) {});
      }
      return;
    }

    _isPreloadingNextVideo = true;
    _preloadedVideoClipId = clip.id;

    VideoPlayerController? controller = _createVideoController(mediaPath: clip.mediaPath, mockUrl: clip.mockUrl);

    if (controller != null) {
      try {
        await controller.initialize();
        await controller.seekTo(clip.trimStart);
        await controller.setVolume(clip.volume * (_isMuted ? 0.0 : 1.0));
        await controller.setPlaybackSpeed(clip.speed);
        await controller.pause();
        if (!_isDisposed && _preloadedVideoClipId == clip.id) {
          _preloadedVideoController = controller;
        } else {
          controller.dispose();
        }
      } catch (e) {
        debugPrint('[ClipTransition] Error preloading next video clip: $e');
        controller.dispose();
      }
    }
    _isPreloadingNextVideo = false;
  }

  Future<void> _playActiveVideoClip({bool clearTransition = false, bool forceInit = false}) async {
    if (_isDisposed || _isVideoInitializing) return;
    if (!_isPlaying && !forceInit) return;

    final active = _getActiveClipAt(_playheadTime);
    final VideoClip? clip = active['clip'];
    final Duration clipStart = active['clipStart'];

    if (clip == null) return;

    if (!clip.isVideo) {
      _isVideoInitializing = false;
      setState(() {
        _selectedVideoClipId = clip.id;
        _currentPlayingVideoClip = clip;
        _isFitMode = clip.isFitMode;
        _videoOffset = clip.offset;
        _videoScale = clip.scale;
        _videoRotation = clip.rotation;
        if (clearTransition) {
          _transitionProgress = 0.0;
          _activeTransitionType = null;
        }
      });
      if (_videoController != null && _videoController!.value.isPlaying) {
        _videoController!.pause().catchError((_) {});
      }
      _prepareUpcomingVideoForImageClip(clip);
      return;
    }

    final bool isSameSource = _isControllerForClip(_videoController, clip) && _videoController!.value.isInitialized;
    final bool isContinuousSameVideo =
        (_currentPlayingVideoClip?.isVideo ?? false) && isSameSource;

    // 1. Hot-swap immediately if preloaded controller is ready for this clip (and not already playing same video continuously)
    if (!isContinuousSameVideo &&
        _preloadedVideoController != null &&
        _preloadedVideoClipId == clip.id &&
        _preloadedVideoController!.value.isInitialized) {
      final preloaded = _preloadedVideoController!;
      if (_videoController != null && _videoController != preloaded) {
        _videoController!.removeListener(_videoListener);
        _videoController!.pause();
        _videoController!.dispose();
      }
      setState(() {
        _videoController = preloaded;
        _preloadedVideoController = preloaded;
        _preloadedVideoClipId = clip.id;
        _selectedVideoClipId = clip.id;
        _currentPlayingVideoClip = clip;
        _isFitMode = clip.isFitMode;
        _videoOffset = clip.offset;
        _videoScale = clip.scale;
        _videoRotation = clip.rotation;
        _isVideoInitializing = false;
        _isInitialized = true;
        if (clearTransition && _activeTransitionType != null) {
          _transitionProgress = 1.0;
          _isHoldingTransitionOverlay = true;
        }
      });
      _videoController!.addListener(_videoListener);
      _videoController!.setVolume(clip.volume * (_isMuted ? 0.0 : 1.0));
      _videoController!.setPlaybackSpeed(clip.speed);
      final elapsedInClip = _playheadTime - clipStart;
      final targetSourceMs = clip.trimStart.inMilliseconds +
          (elapsedInClip.inMilliseconds * (clip.speed > 0 ? clip.speed : 1.0)).round();
      if ((_videoController!.value.position.inMilliseconds - targetSourceMs).abs() > 450) {
        await _videoController!.seekTo(Duration(
            milliseconds: targetSourceMs.clamp(clip.trimStart.inMilliseconds, clip.trimEnd.inMilliseconds)));
      }
      if (_isPlaying && !_isDisposed && !_videoController!.value.isPlaying) {
        _videoController!.play().catchError((_) {});
        _syncAudioTracks();
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_isDisposed && mounted) {
            setState(() {
              _preloadedVideoController = null;
              _preloadedVideoClipId = null;
              _transitionProgress = 0.0;
              _activeTransitionType = null;
              _isHoldingTransitionOverlay = false;
            });
          }
        });
      });
      return;
    }

    if (isSameSource && _preloadedVideoController != null && _preloadedVideoClipId == clip.id) {
      final stalePreload = _preloadedVideoController;
      _preloadedVideoController = null;
      _preloadedVideoClipId = null;
      if (stalePreload != null && stalePreload != _videoController) {
        stalePreload.dispose();
      }
    }

    if (!isSameSource) {
      setState(() {
        _selectedVideoClipId = clip.id;
        _currentPlayingVideoClip = clip;
        _isFitMode = clip.isFitMode;
        _videoOffset = clip.offset;
        _videoScale = clip.scale;
        _videoRotation = clip.rotation;
        _isVideoInitializing = true;
      });
      if (_videoController != null) {
        _videoController!.removeListener(_videoListener);
        _videoController!.pause();
        _videoController!.dispose();
        _videoController = null;
      }

      _videoController = _createVideoController(mediaPath: clip.mediaPath, mockUrl: clip.mockUrl);

      if (_videoController != null) {
        try {
          await _videoController!.initialize();
          _videoController!.setLooping(false);
          _videoController!.addListener(_videoListener);
          _videoController!.setVolume(clip.volume * (_isMuted ? 0.0 : 1.0));
          _videoController!.setPlaybackSpeed(clip.speed);

          final elapsedInClip = _playheadTime - clipStart;
          final targetSourceMs = clip.trimStart.inMilliseconds +
              (elapsedInClip.inMilliseconds * (clip.speed > 0 ? clip.speed : 1.0)).round();
          if (targetSourceMs > 0) {
            await _videoController!.seekTo(Duration(
                milliseconds: targetSourceMs.clamp(clip.trimStart.inMilliseconds, clip.trimEnd.inMilliseconds)));
          }

          if (mounted && !_isDisposed) {
            setState(() {
              _isFitMode = clip.isFitMode;
              _videoOffset = clip.offset;
              _videoScale = clip.scale;
              _videoRotation = clip.rotation;
              _isInitialized = true;
              _isVideoInitializing = false;
            });
          }

          if (_isPlaying && !_isDisposed) {
            await _videoController!.play();
            _syncAudioTracks();
          }
        } catch (e) {
          debugPrint('Error switching video clip: $e');
        } finally {
          if (mounted && !_isDisposed) {
            setState(() {
              _isVideoInitializing = false;
              _isInitialized = true;
            });
          }
        }
      } else {
        setState(() {
          _isVideoInitializing = false;
        });
      }
    } else {
      setState(() {
        _selectedVideoClipId = clip.id;
        _currentPlayingVideoClip = clip;
        _isFitMode = clip.isFitMode;
        _videoOffset = clip.offset;
        _videoScale = clip.scale;
        _videoRotation = clip.rotation;
        _isInitialized = true;
        if (clearTransition && _activeTransitionType != null) {
          _transitionProgress = 1.0;
          _isHoldingTransitionOverlay = true;
        }
      });
      if (clearTransition && _activeTransitionType != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!_isDisposed && mounted) {
              setState(() {
                _transitionProgress = 0.0;
                _activeTransitionType = null;
                _isHoldingTransitionOverlay = false;
              });
            }
          });
        });
      }
      if (_videoController != null) {
        _videoController!.setVolume(clip.volume * (_isMuted ? 0.0 : 1.0));
        _videoController!.setPlaybackSpeed(clip.speed);
      }

      if (_videoController != null && !_isDisposed && !_isVideoInitializing) {
        _isSeekingVideo = true;
        try {
          final elapsedInClip = _playheadTime - clipStart;
          final targetSourceMs = clip.trimStart.inMilliseconds + (elapsedInClip.inMilliseconds * clip.speed).round();

          if (_isPlaying) {
            final int currentSourceMs = _videoController!.value.position.inMilliseconds;
            if ((currentSourceMs - targetSourceMs).abs() > 450) {
              await _videoController!.seekTo(Duration(
                  milliseconds: targetSourceMs.clamp(clip.trimStart.inMilliseconds, clip.trimEnd.inMilliseconds)));
            }
            if (_isPlaying && !_isDisposed && !_videoController!.value.isPlaying) {
              await _videoController!.play();
              _syncAudioTracks();
            }
          } else {
            await _videoController!.seekTo(Duration(
                milliseconds: targetSourceMs.clamp(clip.trimStart.inMilliseconds, clip.trimEnd.inMilliseconds)));
          }
        } catch (e) {
          debugPrint('Error seeking during playActiveVideoClip: $e');
        } finally {
          _isSeekingVideo = false;
        }
      }
    }
  }

  void _seekTimeline(Duration targetTime, {bool syncScroll = true}) {
    setState(() {
      final int ms = targetTime.inMilliseconds.clamp(0, _totalDuration.inMilliseconds);
      _playheadTime = Duration(milliseconds: ms);
      _currentTime = _formatDuration(_playheadTime);
      _updateTransitionProgressForPlayhead(_playheadTime);
    });
    _logTextOverlayPreviewStatus(force: true);
    if (syncScroll) {
      _syncTimelineScrollPosition();
    }

    final active = _getActiveClipAt(_playheadTime);
    final VideoClip? clip = active['clip'];
    final Duration clipStart = active['clipStart'];

    if (clip != null) {
      final elapsedInClip = _playheadTime - clipStart;
      final targetSourceMs = clip.trimStart.inMilliseconds + (elapsedInClip.inMilliseconds * clip.speed).round();

      final bool isSameSource = _isControllerForClip(_videoController, clip) && _videoController!.value.isInitialized;

      if (_selectedVideoClipId != clip.id || _currentPlayingVideoClip?.id != clip.id) {
        setState(() {
          _selectedVideoClipId = clip.id;
          _currentPlayingVideoClip = clip;
          _isFitMode = clip.isFitMode;
          _videoOffset = clip.offset;
          _videoScale = clip.scale;
          _videoRotation = clip.rotation;
        });
      }

      if (clip.isVideo) {
        if (isSameSource && !_isVideoInitializing) {
          if (_videoController != null) {
            _videoController!.seekTo(Duration(milliseconds: targetSourceMs));
          }
        } else if (!_isVideoInitializing) {
          _playActiveVideoClip(forceInit: true);
        }
      } else {
        if (_videoController != null && _videoController!.value.isPlaying) {
          _videoController!.pause().catchError((_) {});
        }
        _prepareUpcomingVideoForImageClip(clip);
      }
    }

    for (final clip in _audioClips) {
      final clipEnd = clip.startTime + clip.duration;
      if (_playheadTime >= clip.startTime && _playheadTime <= clipEnd) {
        final elapsedInClip = _playheadTime - clip.startTime;
        final targetSourceMs = clip.trimStart.inMilliseconds + elapsedInClip.inMilliseconds;

        if (clip.isDownloading || clip.isPlayerLoading) {
          if (clip.isPlaying) {
            clip.audioPlayer.pause().catchError((_) {});
            clip.isPlaying = false;
          }
          continue;
        }

        if (_isPlaying) {
          _playAudioClip(clip, targetSourceMs);
        } else {
          if (clip.isSourceSet) {
            clip.audioPlayer.seek(Duration(milliseconds: targetSourceMs)).catchError((_) {});
          } else {
            final source = clip.localPath != null ? DeviceFileSource(clip.localPath!) : UrlSource(clip.audioUrl);
            clip.isPlayerLoading = true;
            clip.audioPlayer.setSource(source).then((_) {
              clip.isPlayerLoading = false;
              clip.isSourceSet = true;
              clip.audioPlayer.setVolume(clip.volume * (_isAudioTrackMuted ? 0.0 : 1.0)).catchError((_) {});
              clip.audioPlayer.seek(Duration(milliseconds: targetSourceMs)).catchError((_) {});
            }).catchError((_) {
              clip.isPlayerLoading = false;
            });
          }
        }
      } else {
        if (clip.isPlaying) {
          clip.audioPlayer.pause().catchError((_) {});
          clip.isPlaying = false;
        }
      }
    }
  }

  String _formatDuration(Duration duration) {
    String minutes = duration.inMinutes.toString();
    String seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  void _pausePlayback() {
    if (_isPlaying) {
      setState(() {
        _isPlaying = false;
      });
      _playbackTicker?.stop();
      _playbackTimer?.cancel();
      _videoController?.pause();
      _pauseAllAudioClips();
    }
  }

  void _togglePlayback() {
    if (_videoClips.isEmpty) return;

    if (_isPlaying) {
      _pausePlayback();
    } else {
      _isPlaying = true;
      if (_playheadTime >= _totalDuration) {
        _playheadTime = Duration.zero;
      }

      final active = _getActiveClipAt(_playheadTime);
      final VideoClip? clip = active['clip'];
      final bool activeIsVideo = clip?.isVideo ?? widget.isVideo;

      if (activeIsVideo && clip != null && _videoController != null && _videoController!.value.isInitialized) {
        final currentPos = _videoController!.value.position;
        if (currentPos < clip.trimStart || currentPos >= clip.trimEnd) {
          _videoController!.seekTo(clip.trimStart).catchError((_) {});
        }
      }

      _playActiveVideoClip(forceInit: true);
      _startPlaybackTicker();
      _syncAudioTracks();
    }
    setState(() {});
  }

  void _startPlaybackTicker() {
    _playbackTicker?.stop();
    _playbackTicker?.dispose();
    _playbackTimer?.cancel();
    _lastTickerElapsed = Duration.zero;

    _playbackTicker = createTicker((elapsed) {
      if (_isDisposed || !_isPlaying) {
        _playbackTicker?.stop();
        return;
      }

      final Duration delta = _lastTickerElapsed == Duration.zero ? Duration.zero : (elapsed - _lastTickerElapsed);
      _lastTickerElapsed = elapsed;

      if (_isVideoInitializing) {
        return;
      }

      _playheadTime += delta;

      if (_playheadTime >= _totalDuration && _totalDuration > Duration.zero) {
        if (_isVoiceRecording) {
          _playheadTime = _totalDuration;
          _pausePlayback();
          return;
        } else {
          _playheadTime = Duration.zero;
          _currentTime = _formatDuration(_playheadTime);
          _syncTimelineScrollPosition();
          _playActiveVideoClip(clearTransition: true);
          _resetAudioTracksForLoop();
          _activeTransitionType = null;
          _transitionProgress = 0.0;
          return;
        }
      }

      final active = _getActiveClipAt(_playheadTime);
      final VideoClip? clip = active['clip'];
      final Duration clipStart = active['clipStart'];

      if (clip == null) return;

      if (clip.isVideo) {
        if (clip.id != _currentPlayingVideoClip?.id || _videoController == null) {
          _playActiveVideoClip(clearTransition: true);
        } else if (_videoController != null &&
            _videoController!.value.isInitialized &&
            !_isVideoInitializing &&
            !_isSeekingVideo) {
          if (_isPlaying && !_videoController!.value.isPlaying && !_videoController!.value.isBuffering) {
            _videoController!.play().catchError((_) {});
          }

          final int currentSourceMs = _videoController!.value.position.inMilliseconds;
          final int sourceDurMs = _videoController!.value.duration.inMilliseconds;
          final int trimEndMs = clip.trimEnd.inMilliseconds;
          final Duration elapsedInClip = _playheadTime - clipStart;
          final bool isTimelineClipFinished = elapsedInClip >= clip.timelineDuration;
          final bool isSourceFinished = currentSourceMs >= trimEndMs - 30 ||
              (sourceDurMs > 0 && currentSourceMs >= sourceDurMs - 40);

          if (isTimelineClipFinished ||
              (isSourceFinished && elapsedInClip >= clip.timelineDuration - const Duration(milliseconds: 400))) {
            final nextPlayhead = clipStart + clip.timelineDuration;
            if (nextPlayhead >= _totalDuration) {
              _playheadTime = Duration.zero;
              _currentTime = _formatDuration(_playheadTime);
              _syncTimelineScrollPosition();
              _playActiveVideoClip(clearTransition: true);
              _resetAudioTracksForLoop();
              _activeTransitionType = null;
              _transitionProgress = 0.0;
              return;
            } else {
              _playheadTime = nextPlayhead;
              _playActiveVideoClip(clearTransition: true);
              _syncAudioTracks();
              return;
            }
          }
        }
      } else {
        if (_videoController != null &&
            _videoController!.value.isInitialized &&
            _videoController!.value.isPlaying) {
          _videoController!.pause().catchError((_) {});
        }

        if (clip.id != _currentPlayingVideoClip?.id) {
          _currentPlayingVideoClip = clip;
          _selectedVideoClipId = clip.id;
          _isFitMode = clip.isFitMode;
          _videoOffset = clip.offset;
          _videoScale = clip.scale;
          _videoRotation = clip.rotation;
        }

        final Duration elapsedInClip = _playheadTime - clipStart;
        if (elapsedInClip >= clip.timelineDuration) {
          final nextPlayhead = clipStart + clip.timelineDuration;
          if (nextPlayhead >= _totalDuration) {
            _playheadTime = Duration.zero;
            _currentTime = _formatDuration(_playheadTime);
            _syncTimelineScrollPosition();
            _playActiveVideoClip(clearTransition: true);
            _resetAudioTracksForLoop();
            _activeTransitionType = null;
            _transitionProgress = 0.0;
            return;
          } else {
            _playheadTime = nextPlayhead;
            _playActiveVideoClip(clearTransition: true);
            _syncAudioTracks();
            return;
          }
        }
      }

      _updateTransitionProgressForPlayhead(_playheadTime);

      _currentTime = _formatDuration(_playheadTime);
      _syncAudioTracks();
      _syncTimelineScrollPosition();
      _logTextOverlayPreviewStatus();
      setState(() {});
    });

    _playbackTicker!.start();
  }

  void _logTextOverlayPreviewStatus({bool force = false}) {
    if (_textClips.isEmpty) return;
    final int currentStep = (_playheadTime.inMilliseconds / 250).floor();
    if (force || currentStep != _lastTextLogStep) {
      _lastTextLogStep = currentStep;
      final double posSec = _playheadTime.inMilliseconds / 1000.0;
      for (int i = 0; i < _textClips.length; i++) {
        final textClip = _textClips[i];
        final double startSec = textClip.startTime.inMilliseconds / 1000.0;
        final double endSec = (textClip.startTime + textClip.duration).inMilliseconds / 1000.0;
        final bool isVisible =
            _playheadTime >= textClip.startTime && _playheadTime < (textClip.startTime + textClip.duration);
        final int lines = textClip.text.split('\n').length;
        if (isVisible) {
          debugPrint(
              '[TextOverlayPreview]\nposition=${posSec.toStringAsFixed(2)}s\nid=${textClip.id}\nrange=${startSec.toStringAsFixed(2)}s-${endSec.toStringAsFixed(2)}s\nvisible=true\ntextLines=$lines');
        } else {
          debugPrint(
              '[TextOverlayPreview]\nposition=${posSec.toStringAsFixed(2)}s\nid=${textClip.id}\nrange=${startSec.toStringAsFixed(2)}s-${endSec.toStringAsFixed(2)}s\nvisible=false\naction=HIDE');
        }
      }
    }
  }

  List<TextClip> getActiveTextClips(Duration position) {
    if (_textClips.isEmpty) return const [];
    final List<TextClip> active = [];
    for (final clip in _textClips) {
      if (position >= clip.startTime && position < (clip.startTime + clip.duration)) {
        active.add(clip);
      }
    }
    return active;
  }

  void _openTimelineMode() {
    if (_isTimelineMode) return;
    _slideController.forward().then((_) {
      if (mounted) {
        setState(() => _isTimelineMode = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _syncTimelineScrollPosition();
        });
      }
    });
  }

  void _closeTimelineMode() {
    if (!_isTimelineMode) return;
    _slideController.reverse().then((_) {
      if (mounted) {
        setState(() => _isTimelineMode = false);
      }
    });
  }

  Widget _buildDummyOptionInline(IconData icon, String title) {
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
  }

  Widget _buildMediaContent() {
    final active = _getActiveClipAt(_playheadTime);
    final VideoClip? currentClip = active['clip'] ?? _currentPlayingVideoClip;
    final bool isCurrentClipVideo = currentClip?.isVideo ?? widget.isVideo;
    final bool clipFitMode = currentClip?.isFitMode ?? _isFitMode;

    if (isCurrentClipVideo) {
      if (_videoController != null && _videoController!.value.isInitialized) {
        final double ar = _videoController!.value.aspectRatio > 0 ? _videoController!.value.aspectRatio : (9 / 16);
        return FittedBox(
          fit: clipFitMode ? BoxFit.contain : BoxFit.cover,
          child: SizedBox(
            width: 1000,
            height: 1000 / ar,
            child: VideoPlayer(_videoController!),
          ),
        );
      } else if (_preloadedVideoController != null && _preloadedVideoController!.value.isInitialized) {
        final double ar =
            _preloadedVideoController!.value.aspectRatio > 0 ? _preloadedVideoController!.value.aspectRatio : (9 / 16);
        return FittedBox(
          fit: clipFitMode ? BoxFit.contain : BoxFit.cover,
          child: SizedBox(
            width: 1000,
            height: 1000 / ar,
            child: VideoPlayer(_preloadedVideoController!),
          ),
        );
      } else if (currentClip?.thumbnailBytes != null && currentClip!.thumbnailBytes!.isNotEmpty) {
        return Image.memory(
          currentClip.thumbnailBytes!,
          fit: clipFitMode ? BoxFit.contain : BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, err, __) => const Center(
            child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Colors.white38)),
          ),
        );
      } else if (_currentPlayingVideoClip?.thumbnailBytes != null &&
          _currentPlayingVideoClip!.thumbnailBytes!.isNotEmpty) {
        return Image.memory(
          _currentPlayingVideoClip!.thumbnailBytes!,
          fit: clipFitMode ? BoxFit.contain : BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, err, __) => const Center(
            child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Colors.white38)),
          ),
        );
      } else {
        return const Center(
          child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Colors.white38)),
        );
      }
    } else {
      final String? rawImagePath = currentClip?.mediaPath ?? _currentPlayingVideoClip?.mediaPath ?? widget.mediaPath;
      final String? cleanImagePath = rawImagePath != null && rawImagePath.startsWith('file://')
          ? rawImagePath.substring(7)
          : rawImagePath;
      final String? mockUrl = currentClip?.mockUrl ?? _currentPlayingVideoClip?.mockUrl ?? widget.mockUrl;

      if (cleanImagePath != null && File(cleanImagePath).existsSync()) {
        return Image.file(
          File(cleanImagePath),
          fit: clipFitMode ? BoxFit.contain : BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, __, ___) => const Center(
            child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Colors.white38)),
          ),
        );
      } else if (currentClip?.thumbnailBytes != null && currentClip!.thumbnailBytes!.isNotEmpty) {
        return Image.memory(
          currentClip.thumbnailBytes!,
          fit: clipFitMode ? BoxFit.contain : BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        );
      } else if (mockUrl != null && mockUrl.isNotEmpty) {
        return Image.network(
          mockUrl,
          fit: clipFitMode ? BoxFit.contain : BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, __, ___) => const Center(
            child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Colors.white38)),
          ),
        );
      } else if (_currentPlayingVideoClip?.thumbnailBytes != null &&
          _currentPlayingVideoClip!.thumbnailBytes!.isNotEmpty) {
        return Image.memory(
          _currentPlayingVideoClip!.thumbnailBytes!,
          fit: clipFitMode ? BoxFit.contain : BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, err, __) => const Center(
            child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Colors.white38)),
          ),
        );
      } else {
        return const Center(
          child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Colors.white38)),
        );
      }
    }
  }

  Widget _buildToolButton(IconData icon, String label, {Color color = Colors.white, VoidCallback? onTap}) {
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
            Icon(icon, color: color, size: 22),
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

  void _handleExternalVerticalDragStart(DragStartDetails details) {
    _slideDragStartValue = _slideController.value;
    _dragTotalDisplacement = 0.0;
  }

  void _handleExternalVerticalDragUpdate(DragUpdateDetails details) {
    const double dragThresholdDistance = 320.0;
    _dragTotalDisplacement += details.delta.dy;
    final double newProgress =
        (_slideDragStartValue - (_dragTotalDisplacement / dragThresholdDistance)).clamp(0.0, 1.0);
    _slideController.value = newProgress;
  }

  void _handleExternalVerticalDragEnd(DragEndDetails details) {
    final double velocity = details.primaryVelocity ?? 0.0;
    if (velocity < -400.0 || _slideController.value >= 0.35) {
      _slideController.animateTo(1.0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic).then((_) {
        if (mounted) {
          setState(() {
            _isTimelineMode = true;
          });
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _syncTimelineScrollPosition();
          });
        }
      });
    } else {
      _slideController.animateTo(0.0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic).then((_) {
        if (mounted) {
          setState(() {
            _isTimelineMode = false;
            _isVideoSelected = false;
            _selectedVideoClipId = null;
            _selectedAudioClipId = null;
            _selectedTextClipId = null;
          });
        }
      });
    }
  }

  void _handleCloseDragUpdate(DragUpdateDetails details) {
    const double dragThresholdDistance = 320.0;
    _dragTotalDisplacement += details.delta.dy;
    final double newProgress =
        (_slideDragStartValue - (_dragTotalDisplacement / dragThresholdDistance)).clamp(0.0, 1.0);
    _slideController.value = newProgress;
  }

  void _handleCloseDragEnd(DragEndDetails details) {
    final double velocity = details.primaryVelocity ?? 0.0;
    if (velocity > 400.0 || _slideController.value <= 0.65) {
      _slideController.animateTo(0.0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic).then((_) {
        if (mounted) {
          setState(() {
            _isTimelineMode = false;
            _isVideoSelected = false;
            _selectedVideoClipId = null;
            _selectedAudioClipId = null;
            _selectedTextClipId = null;
          });
        }
      });
    } else {
      _slideController.animateTo(1.0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic).then((_) {
        if (mounted) {
          setState(() {
            _isTimelineMode = true;
          });
        }
      });
    }
  }
}
