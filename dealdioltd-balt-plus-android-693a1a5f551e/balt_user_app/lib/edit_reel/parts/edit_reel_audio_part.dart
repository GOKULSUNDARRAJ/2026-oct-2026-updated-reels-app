part of '../../edit_reel_screen.dart';

extension EditReelAudioPart on _EditReelScreenState {
  void _setupAudioClipPlayer(AudioClip clip) {
    clip.audioPlayer.setAudioContext(AudioContext(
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

    clip.audioPlayer.onPlayerStateChanged.listen((state) {
      if (!_isDisposed) {
        clip.isPlaying = (state == PlayerState.playing);
      }
    });

    clip.audioPlayer.onDurationChanged.listen((dur) {
      if (!_isDisposed && dur > Duration.zero) {
        clip.sourceDuration = dur;
      }
    });
  }

  void _preloadAudioClipSource(AudioClip clip) {
    _setupAudioClipPlayer(clip);
    if (clip.isSourceSet || clip.isPlayerLoading) return;
    final String url = clip.audioUrl;
    if (url.isEmpty) return;

    clip.isPlayerLoading = true;
    AudioCacheManager.instance.getCachedFilePath(url).then((cachedPath) {
      Source source;
      if (cachedPath != null && File(cachedPath).existsSync()) {
        source = DeviceFileSource(cachedPath);
        clip.localPath = cachedPath;
      } else if (url.startsWith('http')) {
        source = UrlSource(url);
      } else {
        source = DeviceFileSource(url);
      }

      clip.audioPlayer.setSource(source).then((_) {
        clip.isSourceSet = true;
        clip.isPlayerLoading = false;
        clip.audioPlayer.seek(clip.trimStart).catchError((_) {});
        clip.audioPlayer.setVolume(clip.volume * (_isAudioTrackMuted ? 0.0 : 1.0)).catchError((_) {});
      }).catchError((_) {
        clip.isPlayerLoading = false;
      });
    }).catchError((_) {
      clip.isPlayerLoading = false;
    });
  }

  void _setupCatalogPlayerListeners(AudioPlayer player) {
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

    player.onDurationChanged.listen((dur) {
      if (!_isDisposed) {
        setState(() {
          _audioDuration = dur;
        });
      }
    });

    player.onPositionChanged.listen((pos) {
      if (!_isDisposed) {
        _audioCurrentPosition = pos;
        _audioPositionNotifier.value = pos;

        // Loop audio within trimmer crop window
        if (_isAudioTrimmerOpen && _audioDuration > Duration.zero) {
          final durationLimitMs = _totalDuration.inMilliseconds > 0
              ? _totalDuration.inMilliseconds
              : (_videoController?.value.duration.inMilliseconds ?? 15000);
          final int maxStartMs = (_audioDuration.inMilliseconds - durationLimitMs).clamp(0, _audioDuration.inMilliseconds);
          final int startMs = (_audioTrimStart * _audioDuration.inMilliseconds).round().clamp(0, maxStartMs);
          final endMs = startMs + durationLimitMs;
          
          if (!_isSeekingCatalog) {
            if (pos.inMilliseconds >= endMs || pos.inMilliseconds < startMs - 200) {
              debugPrint('LOGCAT_DEBUG_Music: Loop boundary hit! Seeking to startMs: $startMs ms');
              _isSeekingCatalog = true;
              
              final bool isInactive = player.state == PlayerState.completed || player.state == PlayerState.stopped;
              if (isInactive && _selectedAudioUrl != null) {
                () async {
                  try {
                    final cachedPath = await AudioCacheManager.instance.getCachedFilePath(_selectedAudioUrl!);
                    if (cachedPath != null && File(cachedPath).existsSync()) {
                      await player.play(DeviceFileSource(cachedPath), position: Duration(milliseconds: startMs)).catchError((_) {});
                    } else {
                      await player.play(UrlSource(_selectedAudioUrl!), position: Duration(milliseconds: startMs)).catchError((_) {});
                    }
                  } catch (_) {
                    await player.seek(Duration(milliseconds: startMs)).catchError((_) {});
                    await player.resume().catchError((_) {});
                  } finally {
                    _isSeekingCatalog = false;
                  }
                }();
              } else {
                player.seek(Duration(milliseconds: startMs)).then((_) {
                  _isSeekingCatalog = false;
                }).catchError((_) {
                  _isSeekingCatalog = false;
                });
              }
            }
          }
        }
      }
    });

    player.onPlayerStateChanged.listen((state) {
      if (!_isDisposed) {
        final isPlaying = state == PlayerState.playing;
        setState(() {
          _isMiniPlayerPlaying = isPlaying;
        });
        if (_musicSheetStateSetter != null) {
          _musicSheetStateSetter!(() {});
        }
      }
    });
  }

  void _playAudioClip(AudioClip clip, int targetSourceMs) async {
    _setupAudioClipPlayer(clip);
    if (clip.isSourceSet) {
      debugPrint('[LOGCAT_DEBUG_Music] ⏩ Seeking "${clip.audioName}" to targetSourceMs: $targetSourceMs ms and resuming');
      clip.isPlaying = true;
      clip.audioPlayer.setVolume(clip.volume * (_isAudioTrackMuted ? 0.0 : 1.0)).catchError((_) {});
      clip.audioPlayer.seek(Duration(milliseconds: targetSourceMs)).then((_) {
        if (_isPlaying && !_isDisposed) {
          clip.audioPlayer.resume().catchError((e) {
            debugPrint('[LOGCAT_DEBUG_Music] ❌ Error resuming "${clip.audioName}": $e');
          });
        }
      }).catchError((e) {
        debugPrint('[LOGCAT_DEBUG_Music] ❌ Error seeking "${clip.audioName}": $e');
        if (_isPlaying && !_isDisposed) {
          clip.audioPlayer.resume().catchError((_) {});
        }
      });
    } else {
      if (clip.isPlayerLoading) return;
      clip.isPlayerLoading = true;
      clip.isPlaying = true;

      String urlOrPath = (clip.localPath != null && File(clip.localPath!).existsSync())
          ? clip.localPath!
          : (clip.audioUrl.isNotEmpty ? clip.audioUrl : 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3');

      debugPrint('[LOGCAT_DEBUG_Music] 📂 Loading audio source: $urlOrPath');
      Source source;
      if (urlOrPath.startsWith('http')) {
        final cachedPath = await AudioCacheManager.instance.getCachedFilePath(urlOrPath);
        final cachedFile = File(cachedPath ?? '');
        if (cachedPath != null && cachedFile.existsSync() && cachedFile.lengthSync() > 1000) {
          debugPrint('[LOGCAT_DEBUG_Music] ⚡ Cache hit: $cachedPath');
          source = DeviceFileSource(cachedFile.path);
        } else {
          debugPrint('[LOGCAT_DEBUG_Music] 🌐 Streaming from URL: $urlOrPath');
          source = UrlSource(urlOrPath);
          AudioCacheManager.instance.preCacheTrack(urlOrPath).then((path) {
            if (path != null) {
              clip.localPath = path;
            }
          }).catchError((_) {});
        }
      } else {
        debugPrint('[LOGCAT_DEBUG_Music] 📁 Playing local file: $urlOrPath');
        source = DeviceFileSource(urlOrPath);
      }

      try {
        debugPrint('[LOGCAT_DEBUG_Music] Setting source on player...');
        await clip.audioPlayer.setSource(source);
        clip.isSourceSet = true;
        clip.isPlayerLoading = false;
        await clip.audioPlayer.setVolume(clip.volume * (_isAudioTrackMuted ? 0.0 : 1.0));
        if (targetSourceMs > 0) {
          debugPrint('[LOGCAT_DEBUG_Music] Initial seek to targetSourceMs: $targetSourceMs ms');
          await clip.audioPlayer.seek(Duration(milliseconds: targetSourceMs));
        }
        if (_isPlaying && !_isDisposed) {
          debugPrint('[LOGCAT_DEBUG_Music] ▶ Starting playback...');
          await clip.audioPlayer.resume();
          debugPrint('[LOGCAT_DEBUG_Music] ✅ Playback started successfully');
        } else {
          clip.isPlaying = false;
        }
      } catch (e) {
        clip.isPlayerLoading = false;
        clip.isPlaying = false;
        debugPrint('[LOGCAT_DEBUG_Music] ❌ Error setting source or starting playback: $e');
      }
    }
  }

  void _syncAudioTracks() {
    if (_isDisposed) return;

    for (final clip in _audioClips) {
      final clipEnd = clip.startTime + clip.duration;
      final bool inRange = _playheadTime >= clip.startTime && _playheadTime < clipEnd;

      if (inRange && _isPlaying) {
        final elapsedInClip = _playheadTime - clip.startTime;
        final targetSourceMs = clip.trimStart.inMilliseconds + elapsedInClip.inMilliseconds;

        if (clip.isPlayerLoading) {
          continue;
        }

        final bool isActuallyPlaying = clip.isPlaying && clip.audioPlayer.state == PlayerState.playing;

        if (!isActuallyPlaying) {
          debugPrint('[LOGCAT_DEBUG_Music] 🎯 _syncAudioTracks: Starting/Resuming clip "${clip.audioName}" at playhead ${_playheadTime.inMilliseconds}ms (player state: ${clip.audioPlayer.state})');
          _playAudioClip(clip, targetSourceMs);
        } else {
          // If already playing, check position drift and resync if drifted > 350ms
          clip.audioPlayer.getCurrentPosition().then((pos) {
            if (pos != null && _isPlaying && !_isDisposed) {
              final int currentMs = pos.inMilliseconds;
              final int drift = (currentMs - targetSourceMs).abs();
              if (drift > 350) {
                debugPrint('[LOGCAT_DEBUG_Music] ⏱ Drift detected (${drift}ms) in "${clip.audioName}". Resyncing to $targetSourceMs ms');
                clip.audioPlayer.seek(Duration(milliseconds: targetSourceMs)).catchError((_) {});
              }
            }
          }).catchError((_) {});
        }
      } else {
        if (clip.isPlaying || clip.audioPlayer.state == PlayerState.playing) {
          debugPrint('[LOGCAT_DEBUG_Music] ⏸ _syncAudioTracks: Pausing clip "${clip.audioName}" (inRange: $inRange, isPlaying: $_isPlaying, state: ${clip.audioPlayer.state})');
          clip.audioPlayer.pause().catchError((_) {});
          clip.isPlaying = false;
        }
      }
    }
  }

  void _resetAudioTracksForLoop() {
    if (_isDisposed) return;
    for (final clip in _audioClips) {
      final clipEnd = clip.startTime + clip.duration;
      final bool inRangeAtZero = Duration.zero >= clip.startTime && Duration.zero < clipEnd;

      if (inRangeAtZero && _isPlaying) {
        final targetSourceMs = clip.trimStart.inMilliseconds;
        debugPrint('[LOGCAT_DEBUG_Music] 🔄 Loop reset: Seeking "${clip.audioName}" to trimStart ($targetSourceMs ms) and resuming');
        clip.isPlaying = true;
        clip.audioPlayer.setVolume(clip.volume * (_isAudioTrackMuted ? 0.0 : 1.0)).catchError((_) {});
        clip.audioPlayer.seek(Duration(milliseconds: targetSourceMs)).catchError((e) {
          debugPrint('[LOGCAT_DEBUG_Music] ❌ Loop audio seek error: $e');
        });
        clip.audioPlayer.resume().catchError((e) {
          debugPrint('[LOGCAT_DEBUG_Music] ❌ Loop audio resume error: $e');
        });
      } else {
        if (clip.isPlaying) {
          debugPrint('[LOGCAT_DEBUG_Music] ⏸ Loop reset: Pausing "${clip.audioName}" (not active at 0:00)');
          clip.audioPlayer.pause().catchError((_) {});
          clip.isPlaying = false;
        }
      }
    }
  }

  void _pauseAllAudioClips() {
    for (final clip in _audioClips) {
      if (clip.isPlaying) {
        clip.audioPlayer.pause().catchError((_) {});
        clip.isPlaying = false;
      }
    }
  }

  Future<void> _playCatalogAudio(String url, {Duration? seekTo}) async {
    final audioSw = Stopwatch()..start();
    if (_isDisposed || url.isEmpty) {
      CropPerf.log('audio_play_ignored_disposed_or_empty', details: {'url': CropPerf.sanitizeUrl(url)}, isWarning: true);
      debugPrint('LOGCAT_DEBUG_Music: _playCatalogAudio ignored: page disposed or url empty');
      return;
    }
    CropPerf.log('audio_prepare_start', details: {
      'url': CropPerf.sanitizeUrl(url),
      'seekToMs': seekTo?.inMilliseconds,
      'hasLoadedUrl': _loadedCatalogAudioUrl == url,
    });
    debugPrint('LOGCAT_DEBUG_Music: _playCatalogAudio requested. URL: $url, seekTo: $seekTo');

    if (url == _selectedAudioUrl && _selectedAudioName != null) {
      AudioCacheManager.instance.saveSongMetadata(
        audioUrl: url,
        audioName: _selectedAudioName!,
        artistName: _selectedAudioArtist ?? 'Original Audio',
        imageUrl: _selectedAudioImageUrl ?? '',
      ).catchError((_) {});
    } else if (_pendingAudioMap != null && (_pendingAudioMap!['audioUrl'] ?? '') == url) {
      AudioCacheManager.instance.saveSongMetadata(
        audioUrl: url,
        audioName: _pendingAudioMap!['audioName'] ?? 'Unknown Track',
        artistName: _pendingAudioMap!['artistName'] ?? 'Original Audio',
        imageUrl: _pendingAudioMap!['imageUrl'] ?? '',
      ).catchError((_) {});
    }

    if (_isPlaying) {
      _pausePlayback();
    }

    if (_catalogPlayer != null) {
      await _catalogPlayer!.setVolume(1.0).catchError((_) {});
    }

    if (url == _loadedCatalogAudioUrl && _catalogPlayer != null) {
      try {
        final bool isInactive = _catalogPlayer!.state == PlayerState.completed || _catalogPlayer!.state == PlayerState.stopped;
        debugPrint('LOGCAT_DEBUG_Music: Catalog audio already loaded. isInactive: $isInactive, State: ${_catalogPlayer!.state}');
        
        if (isInactive) {
          final cachedPath = AudioCacheManager.instance.getCachedFilePathSync(url) ??
              await AudioCacheManager.instance.getCachedFilePath(url);
          final source = (cachedPath != null && File(cachedPath).existsSync())
              ? DeviceFileSource(cachedPath)
              : UrlSource(url);
          await _catalogPlayer!.play(source, position: seekTo).catchError((_) {});
        } else {
          if (seekTo != null) {
            CropPerf.log('audio_seek_start', details: {'seekToMs': seekTo.inMilliseconds});
            _catalogPlayer!.seek(seekTo).then((_) {
              CropPerf.log('audio_seek_complete', details: {'seekToMs': seekTo.inMilliseconds});
            }).catchError((e) {
              debugPrint('LOGCAT_DEBUG_Music: Direct seek error: $e');
            });
          } else if (!_isAudioTrimmerOpen) {
            await _catalogPlayer!.seek(Duration.zero).catchError((_) {});
          }
          await _catalogPlayer!.resume().catchError((e) {
            debugPrint('LOGCAT_DEBUG_Music: Resume catalog player error callback: $e');
          });
        }

        final prepareDuration = audioSw.elapsedMilliseconds;
        CropPerf.log('audio_prepare_complete', details: {'durationMs': prepareDuration, 'reused': true});
        CropPerf.log('audio_playback_started', details: {'state': _catalogPlayer?.state.toString()});

        setState(() {
          _isMiniPlayerPlaying = true;
          _isAudioDownloading = false;
          _isAudioLoading = false;
        });
        if (_musicSheetStateSetter != null) {
          _musicSheetStateSetter!(() {});
        }
      } catch (e) {
        CropPerf.log('audio_resume_error', details: {'error': e.toString()}, isWarning: true);
        debugPrint('LOGCAT_DEBUG_Music: Error resuming catalog audio: $e');
      }
      return;
    }

    setState(() {
      _isMiniPlayerPlaying = true;
      _isAudioDownloading = false;
      _isAudioLoading = true;
    });
    if (_musicSheetStateSetter != null) {
      _musicSheetStateSetter!(() {});
    }

    try {
      final cachedPath = AudioCacheManager.instance.getCachedFilePathSync(url) ??
          await AudioCacheManager.instance.getCachedFilePath(url);
      _loadedCatalogAudioUrl = url;
      if (cachedPath != null && File(cachedPath).existsSync()) {
        debugPrint('LOGCAT_DEBUG_Music: Cache hit! Playing catalog audio from cached file: $cachedPath');
        CropPerf.log('audio_source_cached', details: {'path': cachedPath});
        await _catalogPlayer!.play(DeviceFileSource(cachedPath), position: seekTo).catchError((e) {
          CropPerf.log('audio_play_error', details: {'error': e.toString()}, isWarning: true);
          debugPrint('LOGCAT_DEBUG_Music: Play cached file error callback: $e');
        });
      } else {
        debugPrint('LOGCAT_DEBUG_Music: Cache miss! Playing catalog audio directly from URL source: $url');
        CropPerf.log('audio_source_network_url', details: {'url': CropPerf.sanitizeUrl(url)});
        await _catalogPlayer!.play(UrlSource(url), position: seekTo).catchError((e) {
          CropPerf.log('audio_play_error', details: {'error': e.toString()}, isWarning: true);
          debugPrint('LOGCAT_DEBUG_Music: Play UrlSource error callback: $e');
        });
        AudioCacheManager.instance.preCacheTrack(url);
      }

      final prepareDuration = audioSw.elapsedMilliseconds;
      CropPerf.log('audio_prepare_complete', details: {'durationMs': prepareDuration, 'reused': false});
      if (prepareDuration > 500) {
        CropPerf.log('audio_prepare_slow', details: {'durationMs': prepareDuration, 'thresholdMs': 500}, isWarning: true);
      }
      CropPerf.log('audio_playback_started', details: {'state': _catalogPlayer?.state.toString()});
    } catch (e) {
      CropPerf.log('audio_play_exception_fallback', details: {'error': e.toString()}, isWarning: true);
      debugPrint('LOGCAT_DEBUG_Music: Error playing catalog audio: $e. Trying fallback');
      await _catalogPlayer!.stop().catchError((_) {});
      await _catalogPlayer!.play(UrlSource(url), position: seekTo).catchError((err) {
        debugPrint('LOGCAT_DEBUG_Music: Fallback play UrlSource error callback: $err');
      });
      _loadedCatalogAudioUrl = url;
    }
  }

  void _preCacheAudio(String url) {
    if (url.isEmpty) return;
    try {
      final tempDir = Directory.systemTemp.path;
      final fileName = 'audio_cache_${url.hashCode}.mp3';
      final file = File('$tempDir/$fileName');
      if (!file.existsSync() || file.lengthSync() <= 1000) {
        http.get(Uri.parse(url)).then((res) {
          if (res.statusCode == 200) {
            file.writeAsBytesSync(res.bodyBytes);
          }
        }).catchError((_) {});
      }
    } catch (_) {}
  }

  Future<String?> _getCachedAudioPath(String url) async {
    if (url.isEmpty) return null;
    try {
      final tempDir = Directory.systemTemp.path;
      final fileName = 'audio_cache_${url.hashCode}.mp3';
      final file = File('$tempDir/$fileName');
      if (file.existsSync() && file.lengthSync() > 1000) {
        return file.path;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _fetchSongsFromApi(String query, String category, StateSetter setModalState) async {
    if (query.trim().isNotEmpty) {
      setModalState(() {
        _isLoadingApiSongs = true;
      });
    }

    try {
      String searchTerm = query.trim();
      if (searchTerm.isEmpty) {
        if (category == 'Trending') {
          searchTerm = 'anirudh';
        } else if (category == 'Saved') {
          searchTerm = 'vijay';
        } else if (category == 'Original audio') {
          searchTerm = 'thiraitv';
        } else {
          searchTerm = 'anirudh';
        }
      }

      final url = Uri.parse('http://aruvi.thirai.net/api/search?q=${Uri.encodeComponent(searchTerm)}&page=1&limit=30');
      final response = await http.get(url).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded['status'] == true && decoded['songs'] != null) {
          final List<dynamic> rawSongs = decoded['songs'];
          final List<Map<String, dynamic>> fetchedList = [];
          for (final item in rawSongs) {
            final title = item['audioName'] ?? item['name'] ?? item['title'] ?? 'Unknown Track';
            final artist = item['categoryName'] ?? item['artist'] ?? item['artistName'] ?? 'Original Audio';
            final imageUrl = item['imageUrl'] ?? item['image'] ?? item['cover'] ?? '';
            final audioUrl = item['audioUrl'] ?? item['url'] ?? item['mp3'] ?? '';

            if (audioUrl.toString().isNotEmpty) {
              final songMap = {
                'audioName': title,
                'artistName': artist,
                'imageUrl': imageUrl.isNotEmpty
                    ? imageUrl
                    : 'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?w=300',
                'audioUrl': audioUrl,
              };
              fetchedList.add(songMap);
              _preCacheAudio(audioUrl.toString());
            }
          }

          if (fetchedList.isNotEmpty) {
            setModalState(() {
              _apiSongs = fetchedList;
              _isLoadingApiSongs = false;
            });
            return;
          }
        }
      }
    } catch (e) {
      print('Error fetching songs from primary API: $e');
    }

    setModalState(() {
      _isLoadingApiSongs = false;
    });
  }

  void _openAudioDialog() {
    _openMusicPickerSheet(context);
  }

  Widget _buildMusicPickerTopHeader(BuildContext context, double statusBarHeight) {
    return Positioned(
      top: statusBarHeight + 6.0,
      left: 16,
      right: 16,
      child: AnimatedBuilder(
        animation: Listenable.merge([_musicCurveAnimation, _musicExpansionAnimation]),
        builder: (context, child) {
          final double musicVal = _musicCurveAnimation.value;
          if (musicVal <= 0.05) return const SizedBox.shrink();
          final double baseOpacity = ((musicVal - 0.25) / 0.75).clamp(0.0, 1.0);
          final double expandFade = (1.0 - _musicExpansionAnimation.value).clamp(0.0, 1.0);
          final double opacity = baseOpacity * expandFade;
          if (opacity <= 0.01) return const SizedBox.shrink();

          return Opacity(
            opacity: opacity,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GestureDetector(
                  onTap: _closeMusicPicker,
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(
                      color: Color(0xFF202126),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
                  ),
                ),
                if (_selectedAudioName != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF202126),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.music_note_rounded, color: Color(0xFFFFD60A), size: 14),
                        const SizedBox(width: 4),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 130),
                          child: Text(
                            _selectedAudioName!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(width: 36),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildMusicPickerSlidingPanel(BuildContext context) {
    final double screenHeight = MediaQuery.of(context).size.height;
    final double statusBarHeight = MediaQuery.of(context).padding.top;
    final double initialHeight = screenHeight * 0.65;
    final double expandedHeight = screenHeight - statusBarHeight - 8.0;

    final double currentHeight = _isMusicExpanded ? expandedHeight : initialHeight;
    final double bottomOffset = _isMusicOpen ? 0.0 : -expandedHeight;

    return AnimatedPositioned(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      bottom: bottomOffset,
      left: 0,
      right: 0,
      height: currentHeight,
      child: Container(
        decoration: const BoxDecoration(
          color: Color(0xFF141518),
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          boxShadow: [
            BoxShadow(
              color: Colors.black54,
              blurRadius: 16,
              offset: Offset(0, -4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          child: MusicPickerBottomSheet(
            sheetHeight: currentHeight,
            isExpanded: _isMusicExpanded,
            onExpand: _expandMusicPicker,
            onCollapse: _collapseMusicPicker,
            initialSelectedSong: _pendingAudioMap ?? (_selectedAudioName != null ? {
              'audioName': _selectedAudioName,
              'artistName': _selectedAudioArtist ?? 'Original Audio',
              'imageUrl': _selectedAudioImageUrl ?? '',
              'audioUrl': _selectedAudioUrl ?? '',
            } : null),
            onClose: _closeMusicPicker,
            onAudioSelected: (song) {
              final String songUrl = song['audioUrl'] ?? '';
              if (songUrl.isEmpty) return;
              final String songName = (song['audioName'] ?? 'Selected Audio').toString();

              final session = CropPerf.startSession(trackName: songName, url: songUrl);
              session.log('trim_navigation_requested', details: {
                'song': songName,
                'url': CropPerf.sanitizeUrl(songUrl),
              });

              this.setState(() {
                _selectedAudioName = song['audioName'];
                _selectedAudioArtist = song['artistName'];
                _selectedAudioImageUrl = song['imageUrl'];
                _selectedAudioUrl = songUrl;
                _pendingAudioMap = song;
                _audioTrimStart = 0.0;
                _isAudioTrimmerOpen = true;
              });
              _closeMusicPicker();
              _playCatalogAudio(songUrl);
            },
          ),
        ),
      ),
    );
  }

  Widget _buildTabButton(String label) {
    return Container();
  }

  Widget _buildFeaturedCarousel() {
    return Container();
  }

  Widget _buildMusicPanelWidget() {
    final bool showFeatured = _activeMusicTab == 'For you' && !_isLoadingSongs && _modalSongs.isNotEmpty;
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          const SizedBox(height: 12),
          // Top bar with close, title, done
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 24),
                onPressed: () {
                  setState(() {
                    _isMusicOpen = false;
                  });
                },
              ),
              const Text(
                'Music',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              TextButton(
                onPressed: () {
                  setState(() {
                    _isMusicOpen = false;
                  });
                },
                child: const Text('Done', style: TextStyle(color: Color(0xFF007AFF), fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Search Bar
          Container(
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFF2C2C2E),
              borderRadius: BorderRadius.circular(10),
            ),
            child: TextField(
              controller: _musicSearchController,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: const InputDecoration(
                hintText: 'Search music...',
                hintStyle: TextStyle(color: Colors.white38, fontSize: 14),
                prefixIcon: Icon(Icons.search, color: Colors.white38, size: 20),
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Music list
          Expanded(
            child: _isLoadingSongs
                ? const Center(child: CircularProgressIndicator(color: Colors.white))
                : ListView.builder(
                    itemCount: _modalSongs.length,
                    itemBuilder: (context, index) {
                      final song = _modalSongs[index];
                      final bool isSelected = _selectedAudioName == song['audioName'];
                      final audioUrl = song['audioUrl'] ?? '';
                      return ListTile(
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: (song['imageUrl'] != null && song['imageUrl'].isNotEmpty)
                              ? Image.network(song['imageUrl'], width: 44, height: 44, fit: BoxFit.cover)
                              : Container(width: 44, height: 44, color: Colors.white12, child: const Icon(Icons.music_note, color: Colors.white)),
                        ),
                        title: Text(song['audioName'] ?? 'Track', style: TextStyle(color: isSelected ? const Color(0xFF007AFF) : Colors.white, fontWeight: FontWeight.w600)),
                        subtitle: Text(song['artistName'] ?? 'Artist', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                        trailing: IconButton(
                          icon: Icon(
                            isSelected && _isMiniPlayerPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill,
                            color: Colors.white,
                            size: 32,
                          ),
                          onPressed: () {
                            if (isSelected && _isMiniPlayerPlaying) {
                              _catalogPlayer?.pause();
                              setState(() {
                                _isMiniPlayerPlaying = false;
                              });
                            } else {
                              setState(() {
                                _selectedAudioName = song['audioName'];
                                _selectedAudioArtist = song['artistName'];
                                _selectedAudioImageUrl = song['imageUrl'];
                                _selectedAudioUrl = audioUrl;
                              });
                              _playCatalogAudio(audioUrl);
                            }
                          },
                        ),
                        onTap: () {
                          setState(() {
                            _selectedAudioName = song['audioName'];
                            _selectedAudioArtist = song['artistName'];
                            _selectedAudioImageUrl = song['imageUrl'];
                            _selectedAudioUrl = audioUrl;
                            _pendingAudioMap = song;
                            _audioTrimStart = 0.0;
                            _isAudioTrimmerOpen = true;
                          });
                          _playCatalogAudio(audioUrl);
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _enterAudioTrimmer() {
    final Stopwatch trimSw = Stopwatch()..start();
    setState(() {
      _isAudioTrimmerOpen = true;
      _isMusicOpen = false;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      debugPrint('[MusicPerf] Trim screen navigation -> first interactive frame: ${trimSw.elapsedMilliseconds}ms');
      if (_trimScrollController.hasClients) {
        _trimScrollController.addListener(_trimScrollListener);
        final double maxScroll = _trimScrollController.position.maxScrollExtent;
        _trimScrollController.jumpTo(_audioTrimStart * maxScroll);
      }
    });

    if (_selectedAudioUrl != null) {
      _playCatalogAudio(_selectedAudioUrl!, seekTo: Duration(milliseconds: (_audioTrimStart * _audioDuration.inMilliseconds).round()));
    }
  }

  void _trimScrollListener() {
    if (_trimScrollController.hasClients) {
      final double maxScroll = _trimScrollController.position.maxScrollExtent;
      if (maxScroll > 0) {
        setState(() {
          _audioTrimStart = (_trimScrollController.offset / maxScroll).clamp(0.0, 1.0);
        });
      }
    }
  }

  Widget _buildMiniPlayerBar() {
    return GestureDetector(
      onTap: _enterAudioTrimmer,
      child: Container(
        height: 64,
        decoration: const BoxDecoration(
          color: Color(0xFF1E1E20),
          border: Border(top: BorderSide(color: Colors.white10, width: 0.5)),
        ),
        child: Row(
          children: [
            const SizedBox(width: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: _selectedAudioImageUrl != null && _selectedAudioImageUrl!.isNotEmpty
                  ? Image.network(_selectedAudioImageUrl!, width: 44, height: 44, fit: BoxFit.cover)
                  : Container(width: 44, height: 44, color: Colors.white10, child: const Icon(Icons.music_note, color: Colors.white54)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _selectedAudioName ?? 'Selected Audio',
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _selectedAudioArtist ?? 'Original Audio',
                    style: const TextStyle(color: Colors.white54, fontSize: 11),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            IconButton(
              icon: Icon(
                _isMiniPlayerPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled,
                color: Colors.white,
                size: 32,
              ),
              onPressed: () {
                if (_isMiniPlayerPlaying) {
                  _catalogPlayer?.pause();
                  setState(() {
                    _isMiniPlayerPlaying = false;
                  });
                } else if (_selectedAudioUrl != null) {
                  _playCatalogAudio(_selectedAudioUrl!);
                }
              },
            ),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }

  Widget _buildAudioTrimmerScreen() {
    CropPerf.current?.onBuild('AudioTrimmerScreen');
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(child: Container(color: Colors.black)),
            Positioned(
              top: 0, left: 0, right: 0,
              height: 140,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black87, Colors.black.withOpacity(0.0)],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 0, left: 0, right: 0,
              height: 240,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Colors.black87, Colors.black.withOpacity(0.0)],
                  ),
                ),
              ),
            ),
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back, color: Colors.white, size: 24),
                        onPressed: () {
                          CropPerf.log('trim_back_arrow_tapped');
                          CropPerf.current?.dispose();
                          _catalogPlayer?.pause();
                          setState(() {
                            _isAudioTrimmerOpen = false;
                          });
                          _openMusicPickerSheet(context);
                        },
                      ),
                      const Text(
                        'Trim Audio',
                        style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      TextButton(
                        onPressed: () {
                          // Apply trimmed audio to timeline
                          if (_selectedAudioName != null && _selectedAudioUrl != null) {
                            final int reelTotalMs = _totalDuration.inMilliseconds > 0
                                ? _totalDuration.inMilliseconds
                                : (_videoController?.value.duration.inMilliseconds ?? 15000);
                            final songDurationMs = _audioDuration == Duration.zero ? 30000 : _audioDuration.inMilliseconds;
                            final startMs = (_audioTrimStart * songDurationMs).round();
                            final int maxAvailMs = songDurationMs > startMs ? (songDurationMs - startMs) : reelTotalMs;
                            final int initialAudioDurMs = reelTotalMs <= maxAvailMs ? reelTotalMs : maxAvailMs;

                            CropPerf.log('apply_tapped', details: {
                              'startMs': startMs,
                              'durationLimitMs': reelTotalMs,
                            });
                            CropPerf.current?.dispose();

                            final newClip = AudioClip(
                              id: 'audio_${DateTime.now().millisecondsSinceEpoch}',
                              audioName: _selectedAudioName!,
                              artistName: _selectedAudioArtist ?? 'Original Audio',
                              imageUrl: _selectedAudioImageUrl,
                              audioUrl: _selectedAudioUrl!,
                              startTime: Duration.zero,
                              sourceDuration: Duration(milliseconds: songDurationMs),
                              trimStart: Duration(milliseconds: startMs),
                              duration: Duration(milliseconds: initialAudioDurMs.clamp(1000, 600000)),
                              volume: 1.0,
                              audioPlayer: AudioPlayer(),
                            );

                            _setupAudioClipPlayer(newClip);
                            _preloadAudioClipSource(newClip);

                            setState(() {
                              _audioClips.clear();
                              _audioClips.add(newClip);
                              _isAudioTrimmerOpen = false;
                              _isMusicOpen = false;
                            });
                            _musicPickerController.reset();
                            _catalogPlayer?.stop();
                            _syncAudioTracks();
                          } else {
                            CropPerf.log('apply_tapped_without_selection');
                            CropPerf.current?.dispose();
                            setState(() {
                              _isAudioTrimmerOpen = false;
                            });
                          }
                        },
                        child: const Text('Apply', style: TextStyle(color: Color(0xFF007AFF), fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                // Album Art & Title
                Center(
                  child: Column(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: _selectedAudioImageUrl != null && _selectedAudioImageUrl!.isNotEmpty
                            ? Image.network(_selectedAudioImageUrl!, width: 140, height: 140, fit: BoxFit.cover)
                            : Container(width: 140, height: 140, color: Colors.white10, child: const Icon(Icons.music_note, color: Colors.white54, size: 48)),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _selectedAudioName ?? 'Audio Track',
                        style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _selectedAudioArtist ?? 'Artist',
                        style: const TextStyle(color: Colors.white54, fontSize: 14),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                // Waveform Trimmer
                ValueListenableBuilder<Duration>(
                  valueListenable: _audioPositionNotifier,
                  builder: (context, pos, _) {
                    final double songDurationSec = _audioDuration > Duration.zero
                        ? _audioDuration.inMilliseconds / 1000.0
                        : 30.0;
                    final double cropStartSec = _audioTrimStart * songDurationSec;
                    final double cropDurationSec = (_totalDuration.inMilliseconds > 0
                        ? _totalDuration.inMilliseconds
                        : (_videoController?.value.duration.inMilliseconds ?? 15000)) / 1000.0;
                    final double currentSec = pos.inMilliseconds / 1000.0;
                    final double elapsed = currentSec - cropStartSec;
                    final double progress = (_catalogPlayer?.state == PlayerState.playing && elapsed >= 0 && cropDurationSec > 0)
                        ? (elapsed / cropDurationSec).clamp(0.0, 1.0)
                        : 0.0;

                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 24.0),
                      child: WaveformSelector(
                        audioUrl: _selectedAudioUrl,
                        selectedStart: _audioTrimStart,
                        playbackProgress: progress,
                        selectedWidth: 170.0,
                        selectedHeight: 58.0,
                        waveformHeight: 65.0,
                        onSelectionChanged: (start) {
                          _audioTrimStart = start;
                        },
                        onSelectionEnd: (start) {
                          _audioTrimStart = start;
                          final songDurationMs = _audioDuration == Duration.zero ? 30000 : _audioDuration.inMilliseconds;
                          final startMs = (start * songDurationMs).round();
                          if (_selectedAudioUrl != null && _selectedAudioUrl!.isNotEmpty) {
                            _playCatalogAudio(_selectedAudioUrl!, seekTo: Duration(milliseconds: startMs));
                          }
                        },
                      ),
                    );
                  },
                ),
                const SizedBox(height: 16),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _toggleVoiceover() {
    _openVoiceoverSheet();
  }

  void _openVoiceoverSheet() {
    if (!_isTimelineMode) {
      _openTimelineMode();
    }

    int voiceoverCount = _audioClips.where((c) => c.isVoiceover || c.audioName.startsWith('Voiceover')).length + 1;
    bool isRecording = false;
    AudioClip? activeVoiceoverClip;
    Duration recordingStart = Duration.zero;
    Timer? recordTimer;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      isDismissible: false,
      enableDrag: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            void stopRecordingInternal() {
              if (isRecording) {
                isRecording = false;
                recordTimer?.cancel();
                recordTimer = null;
                _pausePlayback();
                _isVoiceRecording = false;
                if (mounted) setState(() {});
              }
            }

            void startRecordingInternal() {
              isRecording = true;
              _isVoiceRecording = true;
              recordingStart = _playheadTime;
              final clipId = 'voiceover_${DateTime.now().millisecondsSinceEpoch}';
              final newClip = AudioClip(
                id: clipId,
                audioName: 'Voiceover $voiceoverCount',
                artistName: 'Voiceover',
                audioUrl: 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-8.mp3',
                startTime: recordingStart,
                sourceDuration: const Duration(minutes: 5),
                trimStart: Duration.zero,
                duration: const Duration(milliseconds: 200),
                volume: 1.0,
                audioPlayer: AudioPlayer(),
                isVoiceover: true,
              );
              _setupAudioClipPlayer(newClip);

              setState(() {
                _audioClips.add(newClip);
                activeVoiceoverClip = newClip;
              });
              setSheetState(() {});

              _togglePlayback();

              recordTimer = Timer.periodic(const Duration(milliseconds: 30), (timer) {
                if (!isRecording) {
                  timer.cancel();
                  return;
                }
                final elapsed = _playheadTime - recordingStart;
                final maxAllowedMs = _totalDuration.inMilliseconds - recordingStart.inMilliseconds;
                if (elapsed.inMilliseconds > 100) {
                  setState(() {
                    activeVoiceoverClip?.duration = Duration(milliseconds: elapsed.inMilliseconds.clamp(0, maxAllowedMs));
                  });
                }
                setSheetState(() {});
                if (_playheadTime >= _totalDuration || !_isPlaying) {
                  setState(() {
                    activeVoiceoverClip?.duration = Duration(milliseconds: maxAllowedMs > 0 ? maxAllowedMs : 200);
                  });
                  stopRecordingInternal();
                  setSheetState(() {});
                }
              });
            }

            final double maxMs = _totalDuration.inMilliseconds > 0 ? _totalDuration.inMilliseconds.toDouble() : 15000.0;
            final double elapsedMs = activeVoiceoverClip != null ? activeVoiceoverClip!.duration.inMilliseconds.toDouble() : 0.0;
            final double recordingProgress = (elapsedMs / maxMs).clamp(0.0, 1.0);

            return Container(
              height: 220,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white30,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () {
                      if (isRecording) {
                        stopRecordingInternal();
                        setSheetState(() {});
                      } else {
                        startRecordingInternal();
                      }
                    },
                    child: SizedBox(
                      width: 80,
                      height: 80,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (isRecording)
                            CustomPaint(
                              size: const Size(80, 80),
                              painter: VoiceoverProgressPainter(
                                progress: recordingProgress,
                                trackColor: const Color(0xFF444444),
                                progressColor: const Color(0xFFE000C9),
                                strokeWidth: 6.0,
                              ),
                            )
                          else
                            Container(
                              width: 80,
                              height: 80,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 4),
                              ),
                            ),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            width: isRecording ? 28 : 58,
                            height: isRecording ? 28 : 58,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(isRecording ? 6 : 29),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      GestureDetector(
                        onTap: () {
                          if (isRecording) {
                            stopRecordingInternal();
                            if (activeVoiceoverClip != null) {
                              setState(() {
                                _audioClips.removeWhere((c) => c.id == activeVoiceoverClip!.id);
                              });
                            }
                          }
                          Navigator.pop(sheetContext);
                        },
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                          child: Text(
                            'Cancel',
                            style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
                          ),
                        ),
                      ),
                      const Text(
                        'Voiceover',
                        style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      GestureDetector(
                        onTap: () {
                          if (isRecording) {
                            stopRecordingInternal();
                          }
                          Navigator.pop(sheetContext);
                        },
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                          child: Text(
                            'Done',
                            style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    ).then((_) {
      if (isRecording) {
        isRecording = false;
        recordTimer?.cancel();
        recordTimer = null;
        _pausePlayback();
        _isVoiceRecording = false;
        if (mounted) setState(() {});
      }
    });
  }

  Future<void> _addAudioClipToTimeline(String title, String artist, String? imgUrl, String url) async {
    _pushUndoState();
    final clipId = 'audio_${DateTime.now().millisecondsSinceEpoch}';
    final newClip = AudioClip(
      id: clipId,
      audioName: title,
      artistName: artist,
      imageUrl: imgUrl,
      audioUrl: url,
      startTime: _playheadTime,
      sourceDuration: const Duration(seconds: 30),
      trimStart: Duration.zero,
      duration: _totalDuration > Duration.zero
          ? Duration(milliseconds: (_totalDuration - _playheadTime).inMilliseconds.clamp(1000, 600000))
          : const Duration(seconds: 15),
      audioPlayer: AudioPlayer(),
    );

    _setupAudioClipPlayer(newClip);

    setState(() {
      newClip.isDownloading = true;
      _audioClips.add(newClip);
      _selectedAudioClipId = clipId;
      _isMusicOpen = false;
      if (!_isTimelineMode) _slideController.reverse();
    });

    try {
      final localPath = await _getOrCreateCachedAudio(url);
      setState(() {
        newClip.localPath = localPath;
        newClip.isDownloading = false;
      });
      _syncAudioTracks();
    } catch (e) {
      setState(() {
        newClip.isDownloading = false;
      });
      _syncAudioTracks();
    }
  }

  Future<String> _getOrCreateCachedAudio(String url) async {
    if (_cachedAudioPaths.containsKey(url)) {
      final localPath = _cachedAudioPaths[url]!;
      if (await File(localPath).exists()) {
        return localPath;
      }
    }

    final tempDir = await getTemporaryDirectory();
    final fileName = 'cached_audio_${url.hashCode}.mp3';
    final file = File('${tempDir.path}/$fileName');

    if (await file.exists()) {
      _cachedAudioPaths[url] = file.path;
      return file.path;
    }

    final response = await http.get(
      Uri.parse(url),
      headers: const {
        'User-Agent': 'Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36',
      },
    );
    if (response.statusCode == 200) {
      await file.writeAsBytes(response.bodyBytes);
      _cachedAudioPaths[url] = file.path;
      return file.path;
    }

    throw Exception('Failed to download audio');
  }

  Future<void> _fetchSongs(String query) async {
    setState(() {
      _isLoadingSongs = true;
    });
    try {
      final response = await http.get(Uri.parse('http://aruvi.thirai.net/api/search?q=${Uri.encodeComponent(query)}&page=1&limit=20')).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded['status'] == true && decoded['songs'] != null && (decoded['songs'] as List).isNotEmpty) {
          setState(() {
            _modalSongs = decoded['songs'];
          });
          for (final song in decoded['songs']) {
            final audioUrl = song['audioUrl'] ?? song['url'] ?? song['mp3'] ?? '';
            if (audioUrl.toString().isNotEmpty) {
              final tempDir = Directory.systemTemp.path;
              final fileName = 'audio_cache_${audioUrl.hashCode}.mp3';
              final file = File('$tempDir/$fileName');
              if (!file.existsSync() || file.lengthSync() <= 1000) {
                http.get(Uri.parse(audioUrl.toString())).then((res) {
                  if (res.statusCode == 200) {
                    file.writeAsBytesSync(res.bodyBytes);
                  }
                }).catchError((_) {});
              }
            }
          }
          setState(() {
            _isLoadingSongs = false;
          });
          return;
        }
      }
    } catch (e) {
      print('Error fetching music: $e');
    }

    // Fallback if API fails or returns no results
    setState(() {
      _modalSongs = List.from(_musicCatalog);
      _isLoadingSongs = false;
    });
  }
}

