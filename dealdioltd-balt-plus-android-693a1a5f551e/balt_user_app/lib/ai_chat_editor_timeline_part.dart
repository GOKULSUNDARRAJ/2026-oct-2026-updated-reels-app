part of 'ai_chat_editor_screen.dart';

extension _AIChatEditorTimelinePart on _AIChatEditorScreenState {
  Widget _buildPreviewContent(bool isVideo) {
    if (_clips.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: Colors.white38));
    }

    final activeClip = _clips[_currentPlayingClipIndex];
    Widget background;
    if (isVideo && _isPlayerInitialized && _videoController != null) {
      background = SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: _videoController!.value.size.width,
            height: _videoController!.value.size.height,
            child: VideoPlayer(_videoController!),
          ),
        ),
      );
    } else {
      if (activeClip.isVideo) {
        if (activeClip.thumbnailBytes != null) {
          background = Image.memory(activeClip.thumbnailBytes!, fit: BoxFit.cover);
        } else {
          background = const Center(child: CircularProgressIndicator(color: Colors.white38));
        }
      } else {
        if (activeClip.mediaPath != null) {
          background = Image.file(File(activeClip.mediaPath!), fit: BoxFit.cover);
        } else if (activeClip.mockUrl != null) {
          background = Image.network(activeClip.mockUrl!, fit: BoxFit.cover);
        } else {
          background = const Center(child: CircularProgressIndicator(color: Colors.white38));
        }
      }
    }

    if (activeClip.colorFilter != null) {
      background = ColorFiltered(
        colorFilter: activeClip.colorFilter!,
        child: background,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;

        return Stack(
          fit: StackFit.expand,
          children: [
            background,
            if (_activeTransitionType != null && _transitionProgress > 0.0)
              Positioned.fill(
                child: IgnorePointer(
                  child: _buildTransitionOverlayWidget(_activeTransitionType!, _transitionProgress),
                ),
              ),
            if (((_showAlignmentGrid && _aligningItemIndex != null) || (_showSizeGrid && _resizingItemIndex != null))) () {
              Offset? pos;
              double factorX = 1.0;
              double factorY = 1.0;
              if (_showAlignmentGrid) {
                if (_aligningItemType == 'text' && _aligningItemIndex! < _texts.length) {
                  pos = _texts[_aligningItemIndex!].position;
                } else if (_aligningItemType == 'sticker' && _aligningItemIndex! < _positions.length) {
                  pos = _positions[_aligningItemIndex!];
                  factorX = 1.0 / 350.0;
                  factorY = 1.0 / 220.0;
                }
              } else if (_showSizeGrid) {
                if (_resizingItemType == 'text' && _resizingItemIndex! < _texts.length) {
                  pos = _texts[_resizingItemIndex!].position;
                } else if (_resizingItemType == 'sticker' && _resizingItemIndex! < _positions.length) {
                  pos = _positions[_resizingItemIndex!];
                  factorX = 1.0 / 350.0;
                  factorY = 1.0 / 220.0;
                }
              }
              if (pos != null) {
                final double lineX = (pos.dx * factorX * w).clamp(0.0, w);
                final double lineY = (pos.dy * factorY * h).clamp(0.0, h);
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanDown: (details) {
                    if (!_showAlignmentGrid) return;
                    final double dx = (details.localPosition.dx / w).clamp(0.0, 1.0);
                    final double dy = (details.localPosition.dy / h).clamp(0.0, 1.0);
                    setState(() {
                      if (_aligningItemType == 'text') {
                        _texts[_aligningItemIndex!].position = Offset(dx, dy);
                      } else if (_aligningItemType == 'sticker') {
                        _positions[_aligningItemIndex!] = Offset(dx * 350.0, dy * 220.0);
                      }
                    });
                  },
                  onPanUpdate: (details) {
                    if (!_showAlignmentGrid) return;
                    final double dx = (details.localPosition.dx / w).clamp(0.0, 1.0);
                    final double dy = (details.localPosition.dy / h).clamp(0.0, 1.0);
                    setState(() {
                      if (_aligningItemType == 'text') {
                        _texts[_aligningItemIndex!].position = Offset(dx, dy);
                      } else if (_aligningItemType == 'sticker') {
                        _positions[_aligningItemIndex!] = Offset(dx * 350.0, dy * 220.0);
                      }
                    });
                  },
                  child: Stack(
                    children: [
                      // Graph Rule of Thirds
                      Positioned(
                        left: w / 3,
                        top: 0,
                        bottom: 0,
                        width: 0.5,
                        child: Container(color: Colors.white24),
                      ),
                      Positioned(
                        left: 2 * w / 3,
                        top: 0,
                        bottom: 0,
                        width: 0.5,
                        child: Container(color: Colors.white24),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        top: h / 3,
                        height: 0.5,
                        child: Container(color: Colors.white24),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 2 * h / 3,
                        height: 0.5,
                        child: Container(color: Colors.white24),
                      ),
                      // Active alignment crosshair indicators
                      Positioned(
                        left: lineX - 0.75,
                        top: 0,
                        bottom: 0,
                        width: 1.5,
                        child: Container(
                          color: const Color(0xFFFFD60A),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        top: lineY - 0.75,
                        height: 1.5,
                        child: Container(
                          color: const Color(0xFFFFD60A),
                        ),
                      ),
                    ],
                  ),
                );
              }
              return const SizedBox.shrink();
            }(),
            if (isVideo && _videoController != null && !_videoController!.value.isPlaying)
              IgnorePointer(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.5),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 40,
                    ),
                  ),
                ),
              ),
            // Render Text Clips
            ..._texts.map((tc) {
              final double durationTotalMs = _getTotalReelDuration().inMilliseconds.toDouble();
              final double progressMs = _playbackProgress * durationTotalMs;
              final double startMs = tc.startTime.inMilliseconds.toDouble();
              final double endMs = startMs + tc.duration.inMilliseconds.toDouble();
              if (progressMs < startMs || progressMs > endMs) {
                return const SizedBox.shrink();
              }

              final double x = (tc.position.dx * w).clamp(0.0, w);
              final double y = (tc.position.dy * h).clamp(0.0, h);
              return Positioned(
                left: x,
                top: y,
                child: Container(
                  padding: tc.hasBackground ? const EdgeInsets.symmetric(horizontal: 6, vertical: 2) : EdgeInsets.zero,
                  decoration: tc.hasBackground 
                      ? BoxDecoration(
                          color: Colors.black.withOpacity(0.55),
                          borderRadius: BorderRadius.circular(4),
                        )
                      : null,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: 40, maxWidth: (w - x - 16).clamp(120.0, w)),
                    child: Text(
                      tc.text,
                      textAlign: tc.alignment,
                      style: TextStyle(
                        color: tc.color,
                        fontSize: (tc.fontSize * (h / 450.0)).clamp(8.0, 75.0),
                        fontFamily: tc.fontFamily,
                        fontWeight: tc.fontFamily == 'Bold' ? FontWeight.bold : FontWeight.normal,
                        shadows: tc.effect == 'Neon' 
                            ? [Shadow(color: tc.color.withOpacity(0.8), blurRadius: 10)]
                            : tc.effect == 'Shadow'
                                ? [const Shadow(color: Colors.black54, offset: Offset(2, 2), blurRadius: 4)]
                                : null,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
            // Render Stickers
            ...List.generate(_stickers.length, (idx) {
              final sticker = _stickers[idx];
              final pos = _positions[idx];

              if (idx < _stickerStartTimes.length && idx < _stickerDurations.length) {
                final double durationTotalMs = _getTotalReelDuration().inMilliseconds.toDouble();
                final double progressMs = _playbackProgress * durationTotalMs;
                final startMs = _stickerStartTimes[idx].inMilliseconds;
                final endMs = startMs + _stickerDurations[idx].inMilliseconds;
                if (progressMs < startMs || progressMs > endMs) {
                  return const SizedBox.shrink();
                }
              }

              final double x = (pos.dx * (w / 350.0)).clamp(0.0, w);
              final double y = (pos.dy * (h / 220.0)).clamp(0.0, h);
              final double scaleVal = idx < _stickerScales.length ? _stickerScales[idx] : 1.0;
              final List<String> emojis = ['🔥', '✨', '😂', '👑', '😎', '🎉', '🌟', '💖', '🎬', '☕'];
              final bool isEmoji = emojis.contains(sticker);
              return Positioned(
                left: x,
                top: y,
                child: Transform.scale(
                  scale: scaleVal,
                  child: isEmoji
                      ? Text(
                          sticker,
                          style: const TextStyle(fontSize: 28),
                        )
                      : _buildPhysicalSticker(sticker),
                ),
              );
            }),
          ],
        );
      },
    );
  }

  Duration _getTotalReelDuration() {
    Duration total = Duration.zero;
    for (final clip in _clips) {
      total += clip.timelineDuration;
    }
    return total == Duration.zero ? const Duration(seconds: 15) : total;
  }

  Widget _buildChatMessage(Map<String, String> msg) {
    if (msg['type'] == 'color_picker') {
      return _buildColorPickerWidget();
    }
    if (msg['type'] == 'sticker_picker') {
      return _buildStickerPickerWidget();
    }
    if (msg['type'] == 'alignment_pad') {
      return _buildAlignmentPadWidget();
    }
    if (msg['type'] == 'size_slider') {
      return _buildSizeSliderWidget();
    }
    if (msg['type'] == 'music_trimmer') {
      return _buildMusicTrimmerWidget();
    }

    final isAi = msg['sender'] == 'ai';
    return Align(
      alignment: isAi ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isAi ? const Color(0xFF2C2C2E) : const Color(0xFF007AFF),
          borderRadius: BorderRadius.circular(16).copyWith(
            topLeft: isAi ? const Radius.circular(0) : const Radius.circular(16),
            topRight: isAi ? const Radius.circular(16) : const Radius.circular(0),
          ),
        ),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
        child: Text(
          msg['text']!,
          style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.4),
        ),
      ),
    );
  }

    Duration _getCurrentPlayheadTime() {
    Duration elapsed = Duration.zero;
    for (int i = 0; i < _currentPlayingClipIndex; i++) {
      if (i < _clips.length) {
        elapsed += _clips[i].timelineDuration;
      }
    }
    if (_videoController != null && _videoController!.value.isInitialized) {
      if (_currentPlayingClipIndex < _clips.length) {
        final clip = _clips[_currentPlayingClipIndex];
        final pos = _videoController!.value.position;
        if (pos > clip.trimStart) {
          elapsed += (pos - clip.trimStart);
        }
      }
    } else {
      if (_currentPlayingClipIndex < _clips.length) {
        final clip = _clips[_currentPlayingClipIndex];
        elapsed += Duration(milliseconds: (clip.timelineDuration.inMilliseconds * _playbackProgress).toInt());
      }
    }
    return elapsed;
  }

  void _onTimelineScroll() {
    if (!_timelineScrollController.hasClients || _isProgrammaticScroll) return;

    if (_isPlaying) {
      _togglePlayPause();
    }

    final double offset = _timelineScrollController.offset;
    final double maxSec = _getTotalReelDuration().inMilliseconds / 1000.0;
    final double targetSeconds = (offset / _pixelsPerSecond).clamp(0.0, maxSec);
    final int targetMs = (targetSeconds * 1000.0).round();
    _seekTimeline(Duration(milliseconds: targetMs));
  }

  void _seekTimeline(Duration targetTime) {
    final Duration totalDuration = _getTotalReelDuration();
    final int clampedMs = targetTime.inMilliseconds.clamp(0, totalDuration.inMilliseconds);
    targetTime = Duration(milliseconds: clampedMs);

    setState(() {
      _playheadTime = targetTime;
    });

    int clipIndex = 0;
    Duration accumulated = Duration.zero;
    for (int i = 0; i < _clips.length; i++) {
      final clip = _clips[i];
      if (targetTime >= accumulated && targetTime <= accumulated + clip.timelineDuration) {
        clipIndex = i;
        break;
      }
      accumulated += clip.timelineDuration;
    }

    if (targetTime >= totalDuration && _clips.isNotEmpty) {
      clipIndex = _clips.length - 1;
      accumulated = totalDuration - _clips.last.timelineDuration;
    }

    final clip = _clips.isNotEmpty && clipIndex < _clips.length ? _clips[clipIndex] : null;
    if (clip != null) {
      final elapsedInClip = _playheadTime - accumulated;
      final bool isSameSource = _videoController != null && _currentPlayingClipIndex == clipIndex;

      if (_currentPlayingClipIndex != clipIndex) {
        setState(() {
          _currentPlayingClipIndex = clipIndex;
          _isPlayerInitialized = false;
        });
      }

      final String pathStr = clip.mediaPath?.toLowerCase() ?? '';
      final bool isPhoto = pathStr.endsWith('.jpg') || pathStr.endsWith('.jpeg') || pathStr.endsWith('.png') || 
          pathStr.endsWith('.webp') || pathStr.endsWith('.gif') || pathStr.endsWith('.heic') || pathStr.endsWith('.heif');

      if (!isPhoto) {
        final targetSourceMs = (clip.trimStart.inMilliseconds + elapsedInClip.inMilliseconds)
            .clamp(clip.trimStart.inMilliseconds, clip.trimEnd.inMilliseconds);
        if (isSameSource && _videoController != null && _videoController!.value.isInitialized) {
          _videoController!.seekTo(Duration(milliseconds: targetSourceMs));
          setState(() {
            _playbackProgress = (targetSourceMs - clip.trimStart.inMilliseconds) / clip.timelineDuration.inMilliseconds;
          });
        } else {
          _playClipAtIndex(clipIndex, seekTime: elapsedInClip, play: false).then((_) {
            if (_videoController != null && _videoController!.value.isInitialized) {
              _videoController!.seekTo(Duration(milliseconds: targetSourceMs));
            }
          });
        }
      } else {
        if (_videoController != null) {
          _videoController!.pause();
          _videoController!.dispose();
          _videoController = null;
        }
        setState(() {
          _playbackProgress = (elapsedInClip.inMilliseconds / clip.timelineDuration.inMilliseconds).clamp(0.0, 1.0);
          _isPlayerInitialized = true;
        });
      }
    }

    if (_chatAudioPlayer != null && _selectedAudioUrl != null && _selectedAudioUrl!.isNotEmpty) {
      final double elapsedMs = _playheadTime.inMilliseconds.toDouble();
      final double audioStartMs = _audioVideoStart * 1000.0;
      final double audioEndMs = (_audioVideoStart + _musicTrimLengthSec) * 1000.0;
      final bool inRange = elapsedMs >= audioStartMs && elapsedMs <= audioEndMs;

      if (inRange) {
        final double elapsedInAudio = elapsedMs - audioStartMs;
        final double maxSeekableMs = _chatAudioDurationMs - (_musicTrimLengthSec * 1000.0);
        final double calculatedTrimStartMs = _audioTrimStart * (maxSeekableMs > 0 ? maxSeekableMs : 0.0);
        final double targetPosMs = calculatedTrimStartMs + elapsedInAudio;
        _chatAudioPlayer?.seek(Duration(milliseconds: targetPosMs.round())).catchError((_) {});
      } else {
        if (_isChatAudioPlaying) {
          _chatAudioPlayer?.pause().catchError((_) {});
          setState(() {
            _isChatAudioPlaying = false;
          });
        }
      }
    }
  }

  bool get _isPlaying => (_videoController != null && _videoController!.value.isPlaying) ||
                         (_photoPlaybackTimer != null && _photoPlaybackTimer!.isActive);

  String _formatDuration(Duration duration) {
    String minutes = duration.inMinutes.toString();
    String seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Widget _buildTimelinePreviewStrip() {
    if (_clips.isEmpty) return const SizedBox.shrink();

    // Create audioClips dynamically from single audio state
    final List<AudioClip> audioClips = [];
    if (_selectedAudioName != null && _selectedAudioName!.isNotEmpty) {
      audioClips.add(AudioClip(
        id: 'ai_audio',
        audioName: _selectedAudioName!,
        artistName: _selectedAudioArtist ?? '',
        imageUrl: _selectedAudioImageUrl,
        audioUrl: _selectedAudioUrl ?? '',
        startTime: Duration(milliseconds: (_audioVideoStart * 1000).toInt()),
        sourceDuration: const Duration(seconds: 300), // dummy
        trimStart: Duration(milliseconds: (_audioTrimStart * 1000).toInt()),
        duration: Duration(milliseconds: (_musicTrimLengthSec * 1000).toInt()),
        audioPlayer: _chatAudioPlayer ?? AudioPlayer(),
      ));
    }

    final double rulerHeight = 32.0; // 28 + 4
    final double videoHeight = 52.0; // 48 + 4
    final double textTracksHeight = _texts.isEmpty ? 36.0 : (_texts.length * 36.0);
    final double audioTracksHeight = audioClips.isEmpty ? 36.0 : (audioClips.length * 36.0);
    final double timelineHeight = rulerHeight + videoHeight + textTracksHeight + audioTracksHeight;

    return Container(
      margin: const EdgeInsets.only(bottom: 16, top: 4),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10, width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              'Active Timeline Highlight',
              style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
              children: [
                GestureDetector(
                  onTap: _togglePlayPause,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: Color(0xFF202126),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _isPlaying ? Icons.pause : Icons.play_arrow,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      '${_formatDuration(_playheadTime)} / ${_formatDuration(_getTotalReelDuration())}',
                      style: const TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w500),
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () {},
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: Color(0xFF202126),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.undo_rounded, color: Colors.white, size: 20),
                  ),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  onTap: () {},
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: Color(0xFF202126),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.redo_rounded, color: Colors.white, size: 20),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: timelineHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 50,
                  color: Colors.transparent,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const SizedBox(height: 32),
                      Container(
                        height: 52,
                        alignment: Alignment.center,
                        child: GestureDetector(
                          onTap: () {
                            setState(() {
                              _isVideoMuted = !_isVideoMuted;
                              _videoController?.setVolume(_isVideoMuted ? 0.0 : 1.0);
                            });
                          },
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: const Color(0xFF202126),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              _isVideoMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                      if (_texts.isEmpty) ...[
                        Container(
                          height: 36,
                          alignment: Alignment.center,
                          child: Container(
                            width: 38,
                            height: 28,
                            decoration: BoxDecoration(
                              color: const Color(0xFF202126),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(Icons.text_fields_rounded, color: Colors.white, size: 16),
                          ),
                        ),
                      ] else ...[
                        for (int i = 0; i < _texts.length; i++) ...[
                          Container(
                            height: 36,
                            alignment: Alignment.center,
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  _selectedTextClipId = _texts[i].id;
                                  _selectedVideoClipId = null;
                                  _selectedAudioClipId = null;
                                });
                              },
                              child: Container(
                                width: 38,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: _selectedTextClipId == _texts[i].id ? const Color(0xFFFFD60A) : const Color(0xFF202126),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  Icons.text_fields_rounded,
                                  color: _selectedTextClipId == _texts[i].id ? Colors.black : Colors.white,
                                  size: 16,
                                ),
                              ),
                            ),
                          ),
                        ]
                      ],
                      if (audioClips.isEmpty) ...[
                        Container(
                          height: 36,
                          alignment: Alignment.center,
                          child: GestureDetector(
                            onTap: () => _openMusicSelectorSheet(),
                            child: Container(
                              width: 38,
                              height: 28,
                              decoration: BoxDecoration(
                                color: const Color(0xFF202126),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.music_note_rounded, color: Colors.white, size: 16),
                            ),
                          ),
                        ),
                      ] else ...[
                        for (int i = 0; i < audioClips.length; i++) ...[
                          Container(
                            height: 36,
                            alignment: Alignment.center,
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  _selectedAudioClipId = audioClips[i].id;
                                  _selectedVideoClipId = null;
                                  _selectedTextClipId = null;
                                });
                              },
                              child: Container(
                                width: 38,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: _selectedAudioClipId == audioClips[i].id ? const Color(0xFFFFD60A) : const Color(0xFF202126),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  Icons.music_note_rounded,
                                  color: _selectedAudioClipId == audioClips[i].id ? Colors.black : Colors.white,
                                  size: 16,
                                ),
                              ),
                            ),
                          ),
                        ]
                      ],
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
                              padding: EdgeInsets.symmetric(
                                horizontal: halfViewport,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildTimelineRuler(),
                                  const SizedBox(height: 4),
                                  _buildVideoTrackRow(),
                                  const SizedBox(height: 4),
                                  if (_texts.isEmpty)
                                    _buildAddTextPlaceholder()
                                  else
                                    ..._texts.asMap().entries.map((e) => Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        _buildTextTrackLayer(e.value, e.key),
                                        const SizedBox(height: 4),
                                      ],
                                    )),
                                  if (audioClips.isEmpty)
                                    _buildAddAudioPlaceholder()
                                  else
                                    ...audioClips.asMap().entries.map((e) => Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        _buildAudioTrackLayer(e.value, e.key),
                                        const SizedBox(height: 4),
                                      ],
                                    )),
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
        ],
      ),
    );
  }

  Widget _buildTimelineRuler() {
    final double durationSeconds = _getTotalReelDuration().inMilliseconds / 1000.0;
    final double trackWidth = durationSeconds * _pixelsPerSecond;
    return SizedBox(
      height: 28,
      width: trackWidth,
      child: Stack(
        clipBehavior: Clip.none,
        children: List.generate(durationSeconds.ceil() + 1, (s) {
          return Positioned(
            left: (s * _pixelsPerSecond) - 20.0,
            width: 40,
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

  Widget _buildVideoTrackRow() {
    final List<Widget> rowItems = [];
    final int clipCount = _clips.length;
    double clipAccumulatedLeft = 0.0;
    double selectedClipLeft = 0.0;
    double selectedClipWidth = 0.0;
    VideoClip? selectedClip;
    double selectedClipHandleWidth = 16.0;

    final int selectedIndex = _clips.indexWhere((c) => c.id == _selectedVideoClipId);

    for (int i = 0; i < clipCount; i++) {
      final clip = _clips[i];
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
                  width: 48,
                  height: 48,
                  margin: const EdgeInsets.symmetric(horizontal: 0.5),
                  color: Colors.white.withOpacity(0.04),
                  child: clip.thumbnailBytes != null
                      ? (clip.colorFilter != null
                          ? ColorFiltered(
                              colorFilter: clip.colorFilter!,
                              child: Image.memory(clip.thumbnailBytes!, width: 48, height: 48, fit: BoxFit.cover),
                            )
                          : Image.memory(clip.thumbnailBytes!, width: 48, height: 48, fit: BoxFit.cover))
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
            setState(() {
              _selectedVideoClipId = clip.id;
              _selectedAudioClipId = null;
              _selectedTextClipId = null;
            });
            _playClipAtIndex(i);
          },
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              clipCard,
              Positioned(
                left: isSelected ? 18.0 : 6.0,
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
    final bool isPlayingVideo = _videoController != null && _videoController!.value.isPlaying;

    if (selectedClip != null && !isPlayingVideo) {
      const double handleWidth = 14.0;

      overlayWidgets.add(
        Positioned(
          left: selectedClipLeft,
          width: selectedClipWidth,
          top: 0,
          bottom: 0,
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFFFFD60A), width: 2.5),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                // Left drag handle
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragUpdate: (details) {
                    final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0 * selectedClip!.speed;
                    final double maxTrimStart = selectedClip!.trimEnd.inMilliseconds - 500.0;
                    final double newTrimStart = (selectedClip!.trimStart.inMilliseconds + deltaMs).clamp(0.0, maxTrimStart);
                    setState(() {
                      selectedClip!.trimStart = Duration(milliseconds: newTrimStart.round());
                    });
                    _seekTimeline(_playheadTime);
                  },
                  child: Container(
                    width: handleWidth,
                    height: double.infinity,
                    decoration: const BoxDecoration(
                      color: Color(0xFFFFD60A),
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(3.5),
                        bottomLeft: Radius.circular(3.5),
                      ),
                    ),
                    child: Center(
                      child: Container(
                        width: 2.5,
                        height: 16.0,
                        decoration: BoxDecoration(
                          color: Colors.black,
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
                    ),
                  ),
                ),
                // Middle cutout where video shows through
                const Expanded(
                  child: SizedBox.expand(),
                ),
                // Right drag handle
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragUpdate: (details) {
                    final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0 * selectedClip!.speed;
                    final double minTrimEnd = selectedClip!.trimStart.inMilliseconds + 500.0;
                    final double maxTrimEnd = selectedClip!.sourceDuration.inMilliseconds.toDouble();
                    final double newTrimEnd = (selectedClip!.trimEnd.inMilliseconds + deltaMs).clamp(minTrimEnd, maxTrimEnd);
                    setState(() {
                      selectedClip!.trimEnd = Duration(milliseconds: newTrimEnd.round());
                    });
                    _seekTimeline(_playheadTime);
                  },
                  child: Container(
                    width: handleWidth,
                    height: double.infinity,
                    decoration: const BoxDecoration(
                      color: Color(0xFFFFD60A),
                      borderRadius: BorderRadius.only(
                        topRight: Radius.circular(3.5),
                        bottomRight: Radius.circular(3.5),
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
        ),
      );
    }

    double currentLeft = 0.0;
    for (int i = 0; i <= clipCount; i++) {
      bool shouldShow = true;
      double separatorLeft = currentLeft - 16.0;

      if (selectedIndex != -1) {
        if (i == selectedIndex || i == selectedIndex + 1) {
          shouldShow = false;
        }
      }

      if (i > 0 && i < clipCount && shouldShow && !isPlayingVideo) {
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
        final clip = _clips[i];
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

  Widget _buildMidAddSeparator(int insertIndex) {
    if (insertIndex < 0 || insertIndex > _clips.length) {
      return const SizedBox(width: 8);
    }
    final bool isEndBoundary = insertIndex == _clips.length;
    final clip = isEndBoundary ? null : _clips[insertIndex];
    final transition = clip?.transition;
    final bool hasTransition = insertIndex > 0 && transition != null && transition.type != TransitionType.none;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (insertIndex > 0 && insertIndex < _clips.length) {
          _openTransitionSelectorSheet(insertIndex);
        }
      },
      child: Container(
        height: 48,
        width: 32,
        alignment: Alignment.center,
        child: Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Center(
            child: hasTransition
                ? Icon(
                    _getTransitionIcon(transition.type),
                    color: Colors.black,
                    size: 12,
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

  Widget _buildAudioTrackLayer(AudioClip clip, int index) {
    final bool isPlayingVideo = _videoController != null && _videoController!.value.isPlaying;
    final bool isSelected = _selectedAudioClipId == clip.id && !isPlayingVideo;
    final double timelineWidth = (_getTotalReelDuration().inMilliseconds / 1000.0) * _pixelsPerSecond;
    final double left = (clip.startTime.inMilliseconds / 1000.0) * _pixelsPerSecond;
    final double maxAvailSec = ((_getTotalReelDuration() - clip.startTime).inMilliseconds / 1000.0).clamp(0.0, double.infinity);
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

    return Container(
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
                  setState(() {
                    _selectedAudioClipId = clip.id;
                    _selectedVideoClipId = null;
                    _selectedTextClipId = null;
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
              left: left,
              width: width,
              height: 32,
              child: Container(
                decoration: BoxDecoration(
                  color: trackBgColor.withOpacity(0.85),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFFFD60A), width: 2.5),
                ),
                child: Row(
                  children: [
                    // Left Handle
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragUpdate: (details) {
                        final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0;
                        final double maxShiftRight = clip.duration.inMilliseconds - 1000.0;
                        final double maxShiftLeft = clip.startTime.inMilliseconds.toDouble();
                        final double effectiveDelta = deltaMs.clamp(-maxShiftLeft, maxShiftRight);
                        
                        final double newStartTimeMs = (clip.startTime.inMilliseconds + effectiveDelta).clamp(0.0, _getTotalReelDuration().inMilliseconds.toDouble());
                        final double newDurationMs = (clip.duration.inMilliseconds - effectiveDelta).clamp(1000.0, clip.sourceDuration.inMilliseconds.toDouble());
                        final double newTrimStartMs = (clip.trimStart.inMilliseconds + effectiveDelta).clamp(0.0, clip.sourceDuration.inMilliseconds - 1000.0);

                        setState(() {
                          clip.startTime = Duration(milliseconds: newStartTimeMs.round());
                          clip.duration = Duration(milliseconds: newDurationMs.round());
                          clip.trimStart = Duration(milliseconds: newTrimStartMs.round());
                        });
                      },
                      child: Container(
                        width: handleWidth,
                        height: double.infinity,
                        decoration: const BoxDecoration(
                          color: Color(0xFFFFD60A),
                          borderRadius: BorderRadius.only(
                            topLeft: Radius.circular(3.5),
                            bottomLeft: Radius.circular(3.5),
                          ),
                        ),
                        child: const Center(
                          child: Icon(Icons.chevron_left_rounded, color: Colors.black, size: 14),
                        ),
                      ),
                    ),
                    // Middle Content
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragUpdate: (details) {
                          final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0;
                          final double maxStart = (_getTotalReelDuration().inMilliseconds - clip.duration.inMilliseconds).toDouble().clamp(0.0, double.infinity);
                          final newStartMs = (clip.startTime.inMilliseconds + deltaMs).clamp(0.0, maxStart);
                          setState(() {
                            clip.startTime = Duration(milliseconds: newStartMs.round());
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          alignment: Alignment.centerLeft,
                          child: Row(
                            children: [
                              Icon(
                                clip.isDownloading ? Icons.cloud_download_outlined : Icons.music_note_rounded,
                                color: Colors.white,
                                size: 14,
                              ),
                              const SizedBox(width: 4),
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
                    // Right Handle
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragUpdate: (details) {
                        final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0;
                        final double maxEndMs = (_getTotalReelDuration() - clip.startTime).inMilliseconds.toDouble();
                        final double maxSourceMs = (clip.sourceDuration - clip.trimStart).inMilliseconds.toDouble();
                        final limitMs = maxEndMs < maxSourceMs ? maxEndMs : maxSourceMs;
                        final newDurationMs = (clip.duration.inMilliseconds + deltaMs).clamp(1000.0, limitMs > 1000.0 ? limitMs : 1000.0);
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
                            topRight: Radius.circular(3.5),
                            bottomRight: Radius.circular(3.5),
                          ),
                        ),
                        child: const Center(
                          child: Icon(Icons.chevron_right_rounded, color: Colors.black, size: 14),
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
  }

  Widget _buildTextTrackLayer(TextClip clip, int index) {
    final bool isPlayingVideo = _videoController != null && _videoController!.value.isPlaying;
    final bool isSelected = _selectedTextClipId == clip.id && !isPlayingVideo;
    final double timelineWidth = (_getTotalReelDuration().inMilliseconds / 1000.0) * _pixelsPerSecond;
    final double left = (clip.startTime.inMilliseconds / 1000.0) * _pixelsPerSecond;
    final double maxAvailSec = ((_getTotalReelDuration() - clip.startTime).inMilliseconds / 1000.0).clamp(0.0, double.infinity);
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

    return Container(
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
                  setState(() {
                    _selectedTextClipId = clip.id;
                    _selectedVideoClipId = null;
                    _selectedAudioClipId = null;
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
              left: left,
              width: width,
              height: 32,
              child: Container(
                decoration: BoxDecoration(
                  color: trackBgColor.withOpacity(0.35),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFFFD60A), width: 2.5),
                ),
                child: Row(
                  children: [
                    // Left Handle
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragUpdate: (details) {
                        final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0;
                        final double maxShiftRight = clip.duration.inMilliseconds - 500.0;
                        final double maxShiftLeft = clip.startTime.inMilliseconds.toDouble();
                        final double effectiveDelta = deltaMs.clamp(-maxShiftLeft, maxShiftRight);

                        final double newStartTimeMs = (clip.startTime.inMilliseconds + effectiveDelta).clamp(0.0, _getTotalReelDuration().inMilliseconds.toDouble());
                        final double newDurationMs = (clip.duration.inMilliseconds - effectiveDelta).clamp(500.0, _getTotalReelDuration().inMilliseconds.toDouble());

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
                            topLeft: Radius.circular(3.5),
                            bottomLeft: Radius.circular(3.5),
                          ),
                        ),
                        child: const Center(
                          child: Icon(Icons.chevron_left_rounded, color: Colors.black, size: 14),
                        ),
                      ),
                    ),
                    // Middle Content
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragUpdate: (details) {
                          final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0;
                          final double maxStart = (_getTotalReelDuration().inMilliseconds - clip.duration.inMilliseconds).toDouble().clamp(0.0, double.infinity);
                          final newStartMs = (clip.startTime.inMilliseconds + deltaMs).clamp(0.0, maxStart);
                          setState(() {
                            clip.startTime = Duration(milliseconds: newStartMs.round());
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          alignment: Alignment.centerLeft,
                          child: Row(
                            children: [
                              const Icon(Icons.text_fields_rounded, color: Color(0xFF90CAFF), size: 14),
                              const SizedBox(width: 4),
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
                    // Right Handle
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragUpdate: (details) {
                        final double deltaMs = (details.delta.dx / _pixelsPerSecond) * 1000.0;
                        final double maxEndMs = (_getTotalReelDuration() - clip.startTime).inMilliseconds.toDouble();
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
                            topRight: Radius.circular(3.5),
                            bottomRight: Radius.circular(3.5),
                          ),
                        ),
                        child: const Center(
                          child: Icon(Icons.chevron_right_rounded, color: Colors.black, size: 14),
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
  }

  Widget _buildAddTextPlaceholder() {
    final double timelineWidth = (_getTotalReelDuration().inMilliseconds / 1000.0) * _pixelsPerSecond;
    return Container(
      height: 32,
      width: timelineWidth,
      padding: const EdgeInsets.symmetric(horizontal: 12.0),
      decoration: BoxDecoration(
        color: const Color(0xFF202126),
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Row(
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          Icon(Icons.add, color: Colors.white54, size: 16),
          SizedBox(width: 4),
          Text('Add text', style: TextStyle(color: Colors.white54, fontSize: 11)),
        ],
      ),
    );
  }

  Widget _buildAddAudioPlaceholder() {
    final double timelineWidth = (_getTotalReelDuration().inMilliseconds / 1000.0) * _pixelsPerSecond;
    return GestureDetector(
      onTap: () => _openMusicSelectorSheet(),
      child: Container(
        height: 32,
        width: timelineWidth,
        padding: const EdgeInsets.symmetric(horizontal: 12.0),
        decoration: BoxDecoration(
          color: const Color(0xFF202126),
          borderRadius: BorderRadius.circular(6),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            Icon(Icons.add, color: Colors.white54, size: 16),
            SizedBox(width: 4),
            Text('Add audio', style: TextStyle(color: Colors.white54, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndInsertClip(int index, bool isVideo) async {
    try {
      final picker = ImagePicker();
      String? path;
      Duration sourceDuration = const Duration(seconds: 3);

      if (isVideo) {
        final XFile? picked = await picker.pickVideo(
          source: ImageSource.gallery,
          maxDuration: const Duration(minutes: 5),
        );
        if (picked == null) {
          setState(() {
            _insertCustomTimeSeconds = null;
            _pendingInsertIndex = null;
            _messages.add({
              'sender': 'ai',
              'text': 'Selection canceled. Let me know what else you would like to edit!'
            });
          });
          _scrollToBottom();
          return;
        }
        path = picked.path;

        final probe = VideoPlayerController.file(File(path));
        try {
          await probe.initialize();
          sourceDuration = probe.value.duration;
        } catch (_) {}
        probe.dispose();
      } else {
        final XFile? picked = await picker.pickImage(
          source: ImageSource.gallery,
        );
        if (picked == null) {
          setState(() {
            _insertCustomTimeSeconds = null;
            _pendingInsertIndex = null;
            _messages.add({
              'sender': 'ai',
              'text': 'Selection canceled. Let me know what else you would like to edit!'
            });
          });
          _scrollToBottom();
          return;
        }
        path = picked.path;
      }

      if (path == null) return;

      final newClip = VideoClip(
        id: 'clip_${DateTime.now().millisecondsSinceEpoch}',
        mediaPath: path,
        sourceDuration: sourceDuration,
        trimStart: Duration.zero,
        trimEnd: sourceDuration,
        thumbnailBytes: null,
      );

      if (_insertCustomTimeSeconds != null && index < _clips.length) {
        final double seconds = _insertCustomTimeSeconds!;
        setState(() {
          _insertCustomTimeSeconds = null;
        });

        double cumulative = 0;
        for (int i = 0; i < index; i++) {
          cumulative += _clips[i].timelineDuration.inMilliseconds / 1000.0;
        }
        final double relativeOffset = seconds - cumulative;

        if (relativeOffset > 0 && relativeOffset < (_clips[index].timelineDuration.inMilliseconds / 1000.0)) {
          final firstHalf = _clips[index];
          final oldTrimEnd = firstHalf.trimEnd;
          final firstHalfNewEnd = firstHalf.trimStart + Duration(milliseconds: (relativeOffset * 1000).toInt());

          final secondHalf = VideoClip(
            id: 'clip_${DateTime.now().millisecondsSinceEpoch}_split',
            mediaPath: firstHalf.mediaPath,
            mockUrl: firstHalf.mockUrl,
            thumbnailBytes: firstHalf.thumbnailBytes,
            sourceDuration: firstHalf.sourceDuration,
            trimStart: firstHalf.trimStart + Duration(milliseconds: (relativeOffset * 1000).toInt()),
            trimEnd: oldTrimEnd,
            speed: firstHalf.speed,
            colorFilter: firstHalf.colorFilter,
            filterName: firstHalf.filterName,
          );

          setState(() {
            firstHalf.trimEnd = firstHalfNewEnd;
            _clips.insert(index + 1, newClip);
            _clips.insert(index + 2, secondHalf);
          });
        } else {
          setState(() {
            _clips.insert(index, newClip);
          });
        }
      } else {
        setState(() {
          final idx = index.clamp(0, _clips.length);
          _clips.insert(idx, newClip);
        });
      }

      setState(() {
        _messages.add({
          'sender': 'ai',
          'text': 'Done! Successfully added the new ${isVideo ? "video" : "image"} clip to your timeline. 🎬'
        });
      });
      _scrollToBottom();

      if (index == 0) {
        _initializePreviewPlayer();
      }
    } catch (e) {
      print('_pickAndInsertClip error: $e');
    }
  }
}
