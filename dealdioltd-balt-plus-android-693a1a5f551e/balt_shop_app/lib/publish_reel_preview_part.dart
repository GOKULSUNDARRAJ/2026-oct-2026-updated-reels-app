part of 'publish_reel_screen.dart';

class EditCoverScreen extends StatefulWidget {
  final String videoPath;
  final String? currentCoverPath;

  const EditCoverScreen({
    Key? key,
    required this.videoPath,
    this.currentCoverPath,
  }) : super(key: key);

  @override
  State<EditCoverScreen> createState() => _EditCoverScreenState();
}

class _EditCoverScreenState extends State<EditCoverScreen> {
  String? _selectedCoverPath;
  VideoPlayerController? _videoController;
  List<Uint8List> _videoFrameThumbnails = [];
  bool _isLoadingFrames = false;
  int _selectedFrameIndex = 0;
  double _scrubValue = 0.0;

  @override
  void initState() {
    super.initState();
    _selectedCoverPath = widget.currentCoverPath;
    if (widget.videoPath.isNotEmpty) {
      _initVideoPlayer();
    }
  }

  Future<void> _initVideoPlayer() async {
    try {
      if (widget.videoPath.startsWith('http')) {
        _videoController = VideoPlayerController.networkUrl(
          Uri.parse(widget.videoPath),
          videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
        );
      } else {
        _videoController = VideoPlayerController.file(
          File(widget.videoPath),
          videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
        );
      }
      await _videoController!.initialize();
      await _videoController!.pause();
      setState(() {});
      _generateVideoFrames();
    } catch (e) {
      debugPrint('Video init error: $e');
    }
  }

  Future<void> _generateVideoFrames() async {
    if (widget.videoPath.isEmpty || widget.videoPath.startsWith('http')) return;
    setState(() => _isLoadingFrames = true);
    try {
      final tempDir = await getTemporaryDirectory();
      final List<Uint8List> frames = [];

      int durationMs = 5000;
      if (_videoController != null && _videoController!.value.isInitialized) {
        durationMs = _videoController!.value.duration.inMilliseconds;
      }
      if (durationMs <= 0) durationMs = 5000;

      final int frameCount = 6;
      final double step = durationMs / frameCount;

      for (int i = 0; i < frameCount; i++) {
        final double sec = (i * step) / 1000.0;
        final outPath = '${tempDir.path}/frame_$i.jpg';
        final command = '-ss ${sec.toStringAsFixed(2)} -i "${widget.videoPath}" -vframes 1 -q:v 2 "$outPath" -y';
        final session = await FFmpegKit.execute(command);
        final returnCode = await session.getReturnCode();
        if (returnCode != null && ReturnCode.isSuccess(returnCode)) {
          final f = File(outPath);
          if (f.existsSync()) {
            frames.add(await f.readAsBytes());
          }
        }
      }

      if (mounted) {
        setState(() {
          _videoFrameThumbnails = frames;
          _isLoadingFrames = false;
        });
      }
    } catch (e) {
      debugPrint('Error generating frames: $e');
      if (mounted) setState(() => _isLoadingFrames = false);
    }
  }

  void _onFrameTap(int index) async {
    if (_videoFrameThumbnails.isEmpty) return;
    final int totalMs = _videoController?.value.duration.inMilliseconds ?? 5000;
    final double step = totalMs / _videoFrameThumbnails.length;
    final int targetMs = (index * step).round();

    if (_videoController != null && _videoController!.value.isInitialized) {
      await _videoController!.seekTo(Duration(milliseconds: targetMs));
      await _videoController!.pause();
    }

    try {
      final tempDir = await getTemporaryDirectory();
      final file = File('${tempDir.path}/selected_cover_$index.jpg');
      await file.writeAsBytes(_videoFrameThumbnails[index]);
      setState(() {
        _selectedFrameIndex = index;
        _scrubValue = index / (_videoFrameThumbnails.length - 1);
        _selectedCoverPath = file.path;
      });
    } catch (e) {
      debugPrint("Error selecting frame: $e");
    }
  }

  void _onScrubChange(double value) async {
    if (_videoController == null || !_videoController!.value.isInitialized) return;
    final int totalMs = _videoController!.value.duration.inMilliseconds;
    final int targetMs = (value * totalMs).round();

    await _videoController!.seekTo(Duration(milliseconds: targetMs));
    await _videoController!.pause();

    int frameIdx = 0;
    if (_videoFrameThumbnails.isNotEmpty) {
      frameIdx = (value * (_videoFrameThumbnails.length - 1)).round().clamp(0, _videoFrameThumbnails.length - 1);
    }

    try {
      final tempDir = await getTemporaryDirectory();
      final outPath = '${tempDir.path}/selected_scrub_cover.jpg';
      final command = '-ss ${(targetMs / 1000.0).toStringAsFixed(2)} -i "${widget.videoPath}" -vframes 1 -q:v 2 "$outPath" -y';
      final session = await FFmpegKit.execute(command);
      final returnCode = await session.getReturnCode();
      if (returnCode != null && ReturnCode.isSuccess(returnCode)) {
        final f = File(outPath);
        if (f.existsSync()) {
          setState(() {
            _scrubValue = value;
            _selectedFrameIndex = frameIdx;
            _selectedCoverPath = f.path;
          });
          return;
        }
      }
    } catch (_) {}

    setState(() {
      _scrubValue = value;
      _selectedFrameIndex = frameIdx;
    });
  }

  Future<void> _pickFromCameraRoll() async {
    try {
      final picker = ImagePicker();
      final XFile? image = await picker.pickImage(source: ImageSource.gallery);
      if (image != null) {
        setState(() {
          _selectedCoverPath = image.path;
        });
      }
    } catch (e) {
      debugPrint('Pick cover error: $e');
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121418),
      appBar: AppBar(
        backgroundColor: const Color(0xFF121418),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Edit cover',
          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context, _selectedCoverPath);
            },
            child: const Text(
              'Done',
              style: TextStyle(color: Color(0xFF3897F0), fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                'Select a cover image from your video or camera roll.',
                style: TextStyle(color: Colors.white70, fontSize: 13),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 12),

            // Main Preview Box
            Expanded(
              child: Center(
                child: Container(
                  width: 220,
                  height: 360,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: const Color(0xFF262626),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: _selectedCoverPath != null && _selectedCoverPath!.isNotEmpty
                      ? (_selectedCoverPath!.startsWith('http')
                          ? Image.network(_selectedCoverPath!, fit: BoxFit.contain)
                          : Image.file(File(_selectedCoverPath!), fit: BoxFit.contain))
                      : (_videoController != null && _videoController!.value.isInitialized
                          ? AspectRatio(
                              aspectRatio: _videoController!.value.aspectRatio,
                              child: VideoPlayer(_videoController!),
                            )
                          : const Center(child: CircularProgressIndicator(color: Color(0xFFEF0028)))),
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Filmstrip Video Seeking & Frame Selector Bar
            if (_isLoadingFrames)
              const SizedBox(
                height: 70,
                child: Center(child: CircularProgressIndicator(color: Color(0xFFEF0028))),
              )
            else if (_videoFrameThumbnails.isNotEmpty)
              Column(
                children: [
                  // Frame thumbnails filmstrip bar with active blue border highlight
                  SizedBox(
                    height: 64,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _videoFrameThumbnails.length,
                      itemBuilder: (context, index) {
                        final bytes = _videoFrameThumbnails[index];
                        final isSelected = _selectedFrameIndex == index;

                        return GestureDetector(
                          onTap: () => _onFrameTap(index),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: 48,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isSelected ? const Color(0xFF3897F0) : Colors.transparent,
                                width: isSelected ? 3 : 0,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Image.memory(bytes, fit: BoxFit.cover),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Video Scrubber Slider for continuous frame seeking
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: SliderTheme(
                      data: SliderThemeData(
                        trackHeight: 3,
                        activeTrackColor: const Color(0xFF3897F0),
                        inactiveTrackColor: Colors.white24,
                        thumbColor: const Color(0xFF3897F0),
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                        overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                      ),
                      child: Slider(
                        value: _scrubValue.clamp(0.0, 1.0),
                        onChanged: _onScrubChange,
                      ),
                    ),
                  ),
                ],
              ),

            const SizedBox(height: 12),

            // "Add from camera roll" button
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF3897F0),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _pickFromCameraRoll,
                  child: const Text(
                    'Add from camera roll',
                    style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ReelVideoPreviewScreen extends StatefulWidget {
  final String mediaPath;
  final bool isVideo;
  final String? filterName;
  final String? audioTitle;
  final String? audioUrl;
  final String? audioPath;
  final List<Map<String, dynamic>>? videoClips;
  final List<Map<String, dynamic>>? textClips;
  final List<Map<String, dynamic>>? audioClips;
  final List<String>? stickers;
  final List<Map<String, double>>? stickerPositions;
  final List<double>? stickerScales;
  final List<double>? stickerRotations;
  final int trimStartMs;
  final int trimEndMs;
  final bool isMuted;
  final double videoVolume;
  final double musicVolume;

  const ReelVideoPreviewScreen({
    super.key,
    required this.mediaPath,
    required this.isVideo,
    this.filterName,
    this.audioTitle,
    this.audioUrl,
    this.audioPath,
    this.videoClips,
    this.textClips,
    this.audioClips,
    this.stickers,
    this.stickerPositions,
    this.stickerScales,
    this.stickerRotations,
    this.trimStartMs = 0,
    this.trimEndMs = 0,
    this.isMuted = false,
    this.videoVolume = 1.0,
    this.musicVolume = 1.0,
  });

  @override
  State<ReelVideoPreviewScreen> createState() => _ReelVideoPreviewScreenState();
}

class _ReelVideoPreviewScreenState extends State<ReelVideoPreviewScreen> with SingleTickerProviderStateMixin {
  final SegmentPlaybackManager _segmentPlayer = SegmentPlaybackManager();
  AudioPlayer? _previewAudioPlayer;
  List<AudioPlayer> _audioPlayersList = [];
  List<Map<String, dynamic>> _audioClipsData = [];
  List<Map<String, dynamic>> _videoClipsData = [];

  bool _isPlaying = true;
  bool _isCompleted = false;
  bool _showControls = true;
  bool _isDisposed = false;
  bool _isVideoReady = false;
  bool _isAudioReady = false;
  final Set<int> _audioLoadingClips = <int>{};
  final Set<int> _audioPlayingClips = <int>{};
  final List<StreamSubscription> _audioSubscriptions = [];
  Timer? _hideControlsTimer;
  Duration _currentPosition = Duration.zero;
  Duration _totalDuration = const Duration(seconds: 15);
  Timer? _progressTimer;

  bool _isWaitingForNextPortion = false;
  int _waitingPortionIndex = -1;

  TransitionType? _previewTransitionType;
  double _previewTransitionProgress = 0.0;
  Map<String, dynamic>? _previewTargetClip;
  int _previewTargetClipIndex = -1;

  bool _isClipReady(int index) {
    if (index < 0 || index >= _videoClipsData.length) return false;
    final clip = _videoClipsData[index];
    if (clip['isVideo'] != true) {
      return true;
    }
    final readySegments = RenderManager.instance.readySegments;
    if (index < readySegments.length && readySegments[index] != null && File(readySegments[index]!).existsSync()) {
      return true;
    }
    final segmentPath = _segmentPlayer.getSegmentPath(index);
    if (segmentPath != null && File(segmentPath).existsSync()) {
      return true;
    }
    final mediaPath = clip['mediaPath']?.toString();
    if (mediaPath != null && mediaPath.isNotEmpty && File(mediaPath).existsSync()) {
      return true;
    }
    return false;
  }

  void _onSegmentsReadyUpdated() {
    if (_isDisposed || !mounted || _isCompleted) return;
    // Keep per-clip playback active in ReelVideoPreviewScreen so live transitions,
    // filters, transforms, text overlays, and stickers match EditReelScreen 1:1
    // without switching to a master video that would either disable Flutter transitions
    // or double-apply filters/overlays.
    setState(() {});
    if (_isWaitingForNextPortion && _waitingPortionIndex >= 0) {
      if (_isClipReady(_waitingPortionIndex)) {
        final targetIndex = _waitingPortionIndex;
        debugPrint('[ReelPreviewLogcat] Portion $targetIndex is now ready! Resuming audio and video at ${_currentPosition.inMilliseconds}ms');
        _isWaitingForNextPortion = false;
        _waitingPortionIndex = -1;

        if (_isPlaying && !_isCompleted) {
          if (_videoClipsData[targetIndex]['isVideo'] == true) {
            _segmentPlayer.seekToSegmentAndOffset(targetIndex, 0, globalTargetMs: _currentPosition.inMilliseconds);
            _segmentPlayer.play();
          }

          final int audioTargetMs = widget.trimStartMs + _currentPosition.inMilliseconds;
          _previewAudioPlayer?.seek(Duration(milliseconds: audioTargetMs)).then((_) {
            if (_isPlaying && !_isWaitingForNextPortion && !_isCompleted) _previewAudioPlayer?.resume();
          });
          for (final p in _audioPlayersList) {
            p.seek(Duration(milliseconds: audioTargetMs)).then((_) {
              if (_isPlaying && !_isWaitingForNextPortion && !_isCompleted) p.resume();
            });
          }
        }
      }
    }
  }

  bool get _isActuallyVideo {
    if (_videoClipsData.length > 1) return true;
    if (RenderManager.instance.isFinalReady && RenderManager.instance.preparedFinalPath != null) return true;
    if (_videoClipsData.isNotEmpty) {
      return _videoClipsData.any((c) {
        final isVid = c['isVideo'] == true;
        final path = (c['mediaPath'] ?? c['mockUrl'] ?? '').toString().toLowerCase();
        final isImg = path.endsWith('.jpg') || path.endsWith('.jpeg') || path.endsWith('.png') || path.endsWith('.webp');
        return isVid || (!isImg && path.isNotEmpty && (path.endsWith('.mp4') || path.endsWith('.mov') || path.endsWith('.mkv')));
      });
    }
    if (!widget.isVideo) return false;
    final path = widget.mediaPath.toLowerCase();
    final isImg = path.endsWith('.jpg') || path.endsWith('.jpeg') || path.endsWith('.png') || path.endsWith('.webp');
    return !isImg && (path.endsWith('.mp4') || path.endsWith('.mov') || (path.isNotEmpty && !path.startsWith('http')));
  }

  int _getClipDurationMs(int index) {
    if (index < 0 || index >= _videoClipsData.length) return 5000;
    final c = _videoClipsData[index];
    final start = (c['trimStartMs'] as num?)?.toInt() ?? 0;
    final end = (c['trimEndMs'] as num?)?.toInt() ?? ((c['sourceDurationMs'] as num?)?.toInt() ?? 5000);
    final speed = (c['speed'] as num?)?.toDouble() ?? 1.0;
    final clipDur = ((end - start) / (speed > 0 ? speed : 1.0)).round();
    return clipDur > 0 ? clipDur : 1000;
  }

  @override
  void initState() {
    super.initState();
    debugPrint('====================================================');
    debugPrint('[ReelPreviewLogcat] ReelVideoPreviewScreen.initState');
    debugPrint('[ReelPreviewLogcat] mediaPath: ${widget.mediaPath}');
    debugPrint('[ReelPreviewLogcat] isVideo widget prop: ${widget.isVideo}');
    debugPrint('[ReelPreviewLogcat] isActuallyVideo: $_isActuallyVideo');
    debugPrint('[ReelPreviewLogcat] audioTitle: ${widget.audioTitle}');
    debugPrint('[ReelPreviewLogcat] audioUrl: ${widget.audioUrl}');
    debugPrint('[ReelPreviewLogcat] audioPath: ${widget.audioPath}');
    debugPrint('[ReelPreviewLogcat] audioClips count: ${widget.audioClips?.length}');
    debugPrint('[ReelPreviewLogcat] trimStartMs: ${widget.trimStartMs}');
    final int previewTrimDurMs = (widget.trimEndMs > widget.trimStartMs)
        ? (widget.trimEndMs - widget.trimStartMs)
        : 15000;
    debugPrint('[MusicTrim] SCREEN = PREVIEW');
    debugPrint('[MusicTrim] musicStartMs = ${widget.trimStartMs}');
    debugPrint('[MusicTrim] musicEndMs = ${widget.trimEndMs}');
    debugPrint('[MusicTrim] musicDurationMs = $previewTrimDurMs');
    debugPrint('[MusicTrim] videoStartMs = 0');
    debugPrint('[MusicTrim] previewStartMs = ${widget.trimStartMs}');

    RenderManager.instance.readySegmentsNotifier.addListener(_onSegmentsReadyUpdated);
    RenderManager.instance.statusNotifier.addListener(_onSegmentsReadyUpdated);

    final rawClips = widget.videoClips;
    if (rawClips != null && rawClips.isNotEmpty) {
      _videoClipsData = List<Map<String, dynamic>>.from(rawClips);
      int totalMs = 0;
      for (final c in _videoClipsData) {
        final start = (c['trimStartMs'] as num?)?.toInt() ?? 0;
        final end = (c['trimEndMs'] as num?)?.toInt() ?? ((c['sourceDurationMs'] as num?)?.toInt() ?? 5000);
        final speed = (c['speed'] as num?)?.toDouble() ?? 1.0;
        final clipDur = ((end - start) / (speed > 0 ? speed : 1.0)).round();
        totalMs += clipDur > 0 ? clipDur : 1000;
      }
      if (totalMs > 0) {
        _totalDuration = Duration(milliseconds: totalMs);
      }
    } else {
      _totalDuration = const Duration(seconds: 15);
    }
    debugPrint('[ReelPreviewLogcat] Calculated _totalDuration: ${_totalDuration.inMilliseconds}ms');

    _initAllMedia();
  }

  Future<void> _initAllMedia() async {
    await _initVideoPlayback();
    await _initAudioPlayback();
    if (_isDisposed || !mounted) return;
    _syncTimelinePlayback(force: true);
    _syncAudioTracks();
    if (_isPlaying) {
      _startProgressTimer();
    }
    _startHideControlsTimer();
  }

  Future<void> _initVideoPlayback() async {
    if (!_isActuallyVideo) {
      debugPrint('[ReelPreviewLogcat] Skipping _segmentPlayer initialization because item is an image reel.');
      return;
    }
    final totalClips = _videoClipsData.isNotEmpty ? _videoClipsData.length : 1;
    final readyList = RenderManager.instance.readySegments;

    final initialList = List<String?>.filled(totalClips, null);
    final trimStartsList = List<int>.filled(totalClips, 0);
    for (int i = 0; i < totalClips; i++) {
      final c = i < _videoClipsData.length ? _videoClipsData[i] : null;
      final bool isClipVideo = c != null
          ? ((c['isVideo'] ?? widget.isVideo) == true)
          : widget.isVideo;
      if (!isClipVideo) {
        initialList[i] = null; // Image clip
        continue;
      }
      final String? pathFromClip = c?['mediaPath']?.toString() ?? c?['mockUrl']?.toString() ?? c?['path']?.toString();
      if (pathFromClip != null && pathFromClip.isNotEmpty && File(pathFromClip).existsSync()) {
        initialList[i] = pathFromClip;
        trimStartsList[i] = (c?['trimStartMs'] as num?)?.toInt() ?? 0;
      } else if (i < readyList.length && readyList[i] != null && File(readyList[i]!).existsSync()) {
        initialList[i] = readyList[i];
        trimStartsList[i] = 0;
      } else if (widget.mediaPath.isNotEmpty && File(widget.mediaPath).existsSync()) {
        initialList[i] = widget.mediaPath;
        trimStartsList[i] = (c?['trimStartMs'] as num?)?.toInt() ?? 0;
      }
    }
    if (initialList[0] == null && widget.isVideo && widget.mediaPath.isNotEmpty && File(widget.mediaPath).existsSync()) {
      initialList[0] = widget.mediaPath;
    }

    final bool hasMusic = (widget.audioUrl != null && widget.audioUrl!.isNotEmpty) ||
        (widget.audioPath != null && widget.audioPath!.isNotEmpty) ||
        (widget.audioClips != null && widget.audioClips!.isNotEmpty) ||
        (widget.audioTitle != null && widget.audioTitle!.isNotEmpty);

    final double effectiveVideoVol = widget.isMuted ? 0.0 : widget.videoVolume;
    final double effectiveMusicVol = widget.musicVolume;

    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoAudioSync] PREVIEW");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoAudioSync] videoVolume = $effectiveVideoVol");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoAudioSync] musicVolume = $effectiveMusicVol");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoAudioSync] originalVideoAudio = ${effectiveVideoVol > 0 ? 'ENABLED' : 'DISABLED'}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] SCREEN = PREVIEW");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] hasSelectedMusic = $hasMusic");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] videoVolume = $effectiveVideoVol");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] musicVolume = $effectiveMusicVol");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] trimStartMs = ${widget.trimStartMs}");
    if (widget.isVideo) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] Starting original video audio");
    }
    if (hasMusic) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusic] Starting selected music");
    }

    debugPrint('[ReelPreviewLogcat] Initializing _segmentPlayer with ${initialList.where((s) => s != null).length}/$totalClips video segments (hasMusic: $hasMusic)');
    debugPrint("LOGCAT_DEBUG_UPLOAD: [PendingVideoAudio] PREVIEW");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [PendingVideoAudio] source = ${initialList[0] ?? widget.mediaPath}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [PendingVideoAudio] initialized = true");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [PendingVideoAudio] volume = $effectiveVideoVol");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [PendingVideoAudio] isPlaying = true");
    _isVideoReady = false;
    _currentPlayingClipIndex = 0;

    await _segmentPlayer.initialize(
      initialSegments: initialList,
      segmentTrimStartsMs: trimStartsList,
      totalExpectedSegments: totalClips,
      masterPath: null,
      hasBackgroundAudio: hasMusic,
      isMuted: widget.isMuted,
      videoVolume: widget.videoVolume,
    );

    final bool isFirstClipVideo = _videoClipsData.isNotEmpty
        ? ((_videoClipsData[0]['isVideo'] ?? _isActuallyVideo) == true)
        : _isActuallyVideo;
    if (isFirstClipVideo) {
      final startOffset = _videoClipsData.isNotEmpty ? ((_videoClipsData[0]['trimStartMs'] as num?)?.toInt() ?? 0) : 0;
      await _segmentPlayer.seekToSegmentAndOffset(0, startOffset, globalTargetMs: 0, isManualSeek: true);
    }
    _isVideoReady = true;
    debugPrint('[ReelPreviewLogcat] ✅ _isVideoReady = true for ReelVideoPreviewScreen');

    _segmentPlayer.onLoop = () {
      if (_isDisposed || !mounted) return;
      debugPrint('[ReelPreviewLogcat] 🔁 Segment player looped.');
    };
  }

  int _loopCount = 0;
  int _currentPlayingClipIndex = -1;
  DateTime? _lastTimerTick;

  void _resetAndPlayAudio() {
    _loopCount++;
    _audioLoadingClips.clear();
    _audioPlayingClips.clear();

    debugPrint('''
[ReelPreviewLogcat] 🔁 _resetAndPlayAudio (Loop #$_loopCount):
  - Master Timeline Reset : 0 ms
  - Resetting ${_audioPlayersList.length} audio tracks for loop at 0:00...
''');
    if (_previewAudioPlayer != null) {
      if (_isPlaying && !_isDisposed && mounted) {
        _audioPlayingClips.add(0);
      }
      _previewAudioPlayer!.seek(Duration(milliseconds: widget.trimStartMs)).then((_) {
        if (_isPlaying && !_isDisposed && mounted) {
          _previewAudioPlayer!.resume().catchError((_) {});
        }
      }).catchError((_) {});
    }
    for (int i = 0; i < _audioPlayersList.length && i < _audioClipsData.length; i++) {
      final p = _audioPlayersList[i];
      final ac = _audioClipsData[i];
      final int startTimeMs = (ac['startTimeMs'] as num?)?.toInt() ?? 0;
      final int trimStartMs = (ac['trimStartMs'] as num?)?.toInt() ?? widget.trimStartMs;

      if (startTimeMs == 0 && _isPlaying) {
        _audioPlayingClips.add(i);
        debugPrint('[ReelPreviewLogcat] 🔊 Resetting active audio clip #$i at 0:00 (trimStart: $trimStartMs ms)');
        p.seek(Duration(milliseconds: trimStartMs)).then((_) {
          if (_isPlaying && !_isDisposed && mounted && _audioPlayingClips.contains(i)) {
            p.resume().catchError((_) {});
          }
        }).catchError((_) {});
      } else {
        debugPrint('[ReelPreviewLogcat] ⏸ Pausing audio clip #$i at 0:00 (scheduled for ${startTimeMs}ms)');
        p.pause().catchError((_) {});
        p.seek(Duration(milliseconds: trimStartMs)).catchError((_) {});
      }
    }
  }

  void _syncAudioTracks() {
    if (_isDisposed || !mounted || !_isAudioReady) return;

    if (_audioPlayersList.isNotEmpty && _audioClipsData.isNotEmpty) {
      final int posMs = _currentPosition.inMilliseconds;
      for (int i = 0; i < _audioPlayersList.length && i < _audioClipsData.length; i++) {
        final player = _audioPlayersList[i];
        final ac = _audioClipsData[i];

        final int startTimeMs = (ac['startTimeMs'] as num?)?.toInt() ?? 0;
        final int durationMs = (ac['durationMs'] as num?)?.toInt() ?? _totalDuration.inMilliseconds;
        final int trimStartMs = (ac['trimStartMs'] as num?)?.toInt() ?? widget.trimStartMs;
        final int endTimeMs = startTimeMs + durationMs;

        final bool inRange = posMs >= startTimeMs && posMs < endTimeMs;

        if (inRange && _isPlaying && !_isWaitingForNextPortion && !_isCompleted) {
          if (_audioLoadingClips.contains(i)) continue;

          if (!_audioPlayingClips.contains(i)) {
            _audioLoadingClips.add(i);
            _audioPlayingClips.add(i);

            final int elapsedInClip = posMs - startTimeMs;
            final int targetSourceMs = trimStartMs + elapsedInClip;

            debugPrint('[ReelPreviewLogcat] 🎯 Starting audio clip #$i ("${ac['audioName'] ?? 'clip'}") at timeline ${posMs}ms (seek: ${targetSourceMs}ms)');
            player.seek(Duration(milliseconds: targetSourceMs)).then((_) {
              _audioLoadingClips.remove(i);
              if (_isPlaying && !_isDisposed && mounted && !_isCompleted && !_isWaitingForNextPortion && _audioPlayingClips.contains(i)) {
                player.resume().catchError((e) {
                  debugPrint('[ReelPreviewLogcat] clip #$i resume error: $e');
                });
              }
            }).catchError((e) {
              _audioLoadingClips.remove(i);
              _audioPlayingClips.remove(i);
            });
          }
        } else {
          if (_audioPlayingClips.contains(i) || _audioLoadingClips.contains(i)) {
            _audioPlayingClips.remove(i);
            _audioLoadingClips.remove(i);
            debugPrint('[ReelPreviewLogcat] ⏸ Pausing audio clip #$i ("${ac['audioName'] ?? 'clip'}") (timeline: ${posMs}ms, outside ${startTimeMs}-${endTimeMs}ms)');
            player.pause().catchError((_) {});
          }
        }
      }
    } else if (_previewAudioPlayer != null) {
      if (_isPlaying && !_isCompleted && !_isWaitingForNextPortion) {
        if (!_audioPlayingClips.contains(0)) {
          _audioPlayingClips.add(0);
          _previewAudioPlayer!.resume().catchError((_) {});
        }
      } else {
        if (_audioPlayingClips.contains(0)) {
          _audioPlayingClips.remove(0);
          _previewAudioPlayer!.pause().catchError((_) {});
        }
      }
    }
  }

  Future<void> _initAudioPlayback() async {
    if (_isDisposed || !mounted) return;
    _isAudioReady = false;
    _audioLoadingClips.clear();
    _audioPlayingClips.clear();

    debugPrint('[ReelPreviewLogcat] _initAudioPlayback starting...');
    final rawAudioClips = widget.audioClips;
    if (rawAudioClips != null && rawAudioClips.isNotEmpty) {
      _audioClipsData = List<Map<String, dynamic>>.from(rawAudioClips);
      debugPrint('[ReelPreviewLogcat] Processing ${_audioClipsData.length} audio clips in list:');
      for (int k = 0; k < _audioClipsData.length; k++) {
        final ac = _audioClipsData[k];
        final int startMs = (ac['startTimeMs'] as num?)?.toInt() ?? 0;
        final int durMs = (ac['durationMs'] as num?)?.toInt() ?? 0;
        final int trimMs = (ac['trimStartMs'] as num?)?.toInt() ?? 0;
        final int endMs = startMs + durMs;
        debugPrint('[MusicTrim] Clip #$k: "${ac['audioName'] ?? 'Audio'}" | Timeline: ${startMs}ms - ${endMs}ms (${durMs}ms) | SourceTrim: ${trimMs}ms');
      }
      for (int i = 0; i < _audioClipsData.length; i++) {
        if (_isDisposed || !mounted) return;
        final ac = _audioClipsData[i];
        final player = AudioPlayer();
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
        _audioPlayersList.add(player);

        final String? localPath = ac['localPath']?.toString() ?? ac['audioPath']?.toString();
        final String? audioUrl = ac['audioUrl']?.toString();

        Source source;
        if (localPath != null && localPath.isNotEmpty && File(localPath).existsSync()) {
          source = DeviceFileSource(localPath);
        } else if (audioUrl != null && audioUrl.isNotEmpty && audioUrl.startsWith('http')) {
          final cached = await AudioCacheManager.instance.getCachedFilePath(audioUrl);
          if (cached != null && File(cached).existsSync() && File(cached).lengthSync() > 1000) {
            source = DeviceFileSource(cached);
          } else {
            source = UrlSource(audioUrl);
            AudioCacheManager.instance.preCacheTrack(audioUrl).catchError((_) {});
          }
        } else if (widget.audioPath != null && File(widget.audioPath!).existsSync()) {
          source = DeviceFileSource(widget.audioPath!);
        } else if (widget.audioUrl != null && widget.audioUrl!.startsWith('http')) {
          final cached = await AudioCacheManager.instance.getCachedFilePath(widget.audioUrl!);
          if (cached != null && File(cached).existsSync() && File(cached).lengthSync() > 1000) {
            source = DeviceFileSource(cached);
          } else {
            source = UrlSource(widget.audioUrl!);
            AudioCacheManager.instance.preCacheTrack(widget.audioUrl!).catchError((_) {});
          }
        } else if (audioUrl != null && audioUrl.isNotEmpty) {
          source = UrlSource(audioUrl);
        } else if (localPath != null && localPath.isNotEmpty) {
          source = DeviceFileSource(localPath);
        } else {
          source = UrlSource('https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3');
        }

        try {
          final int clipTrimStartMs = (ac['trimStartMs'] as num?)?.toInt() ?? 0;
          final double vol = (ac['volume'] as num?)?.toDouble() ?? 1.0;

          await player.setVolume(vol > 0 ? vol : 1.0).catchError((_) {});
          await player.setReleaseMode(ReleaseMode.stop).catchError((_) {});
          await player.setSource(source).catchError((e) {
            debugPrint('[ReelPreviewLogcat] setSource error: $e');
          });
          if (_isDisposed || !mounted) {
            player.dispose().catchError((_) {});
            return;
          }

          if (clipTrimStartMs > 0) {
            debugPrint('[ReelPreviewLogcat] Pre-seeking clip #$i to $clipTrimStartMs ms');
            await player.seek(Duration(milliseconds: clipTrimStartMs)).catchError((_) {});
          }
        } catch (e, st) {
          debugPrint('[ReelPreviewLogcat] Clip #$i ERROR during audio init: $e\n$st');
        }
      }

      if (_isDisposed || !mounted) return;
      _isAudioReady = true;
      _syncAudioTracks();
    } else {
      String? urlStr = widget.audioUrl ?? widget.audioPath;
      if (urlStr == null || urlStr.isEmpty) {
        if (widget.audioTitle != null && widget.audioTitle!.isNotEmpty) {
          urlStr = 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3';
        }
      }

      if (urlStr != null && urlStr.isNotEmpty) {
        try {
          final player = AudioPlayer();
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
          _previewAudioPlayer = player;

          Source source;
          if (urlStr.startsWith('http')) {
            final cached = await AudioCacheManager.instance.getCachedFilePath(urlStr);
            if (cached != null && File(cached).existsSync() && File(cached).lengthSync() > 1000) {
              source = DeviceFileSource(cached);
            } else {
              source = UrlSource(urlStr);
              AudioCacheManager.instance.preCacheTrack(urlStr).catchError((_) {});
            }
          } else if (File(urlStr).existsSync()) {
            source = DeviceFileSource(urlStr);
          } else {
            source = UrlSource('https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3');
          }

          await player.setVolume(widget.musicVolume).catchError((_) {});
          await player.setReleaseMode(ReleaseMode.stop).catchError((_) {});
          await player.setSource(source).catchError((e) {
            debugPrint('[ReelPreviewLogcat] Single player setSource error: $e');
          });
          if (_isDisposed || !mounted) {
            player.dispose().catchError((_) {});
            return;
          }

          if (widget.trimStartMs > 0) {
            debugPrint('[ReelPreviewLogcat] Seeking single audio to ${widget.trimStartMs} ms');
            await player.seek(Duration(milliseconds: widget.trimStartMs)).catchError((_) {});
          }
          if (_isDisposed || !mounted) {
            player.dispose().catchError((_) {});
            return;
          }

          _isAudioReady = true;
          if (_isPlaying && !_isCompleted && !_isWaitingForNextPortion) {
            _audioPlayingClips.add(0);
            debugPrint('[ReelPreviewLogcat] Starting single audio playback from ${widget.trimStartMs} ms');
            await player.resume().catchError((e) {
              debugPrint('[ReelPreviewLogcat] Single player resume error: $e');
            });
          }
        } catch (e, st) {
          debugPrint('[ReelPreviewLogcat] Single audio ERROR during audio init: $e\n$st');
        }
      } else {
        _isAudioReady = true;
      }
    }
  }

  void _syncTimelinePlayback({bool force = false}) {
    if (_isDisposed || !mounted || (!_isVideoReady && !force)) return;

    if (_segmentPlayer.isMasterActive) {
      if (force && _segmentPlayer.activeController != null && _segmentPlayer.activeController!.value.isInitialized) {
        _segmentPlayer.activeController!.seekTo(_currentPosition).catchError((_) {});
      }
      return;
    }

    int accumulatedMs = 0;
    int targetClipIndex = 0;
    int targetOffsetMs = _currentPosition.inMilliseconds;

    for (int i = 0; i < _videoClipsData.length; i++) {
      final dur = _getClipDurationMs(i);
      if (_currentPosition.inMilliseconds < accumulatedMs + dur) {
        targetClipIndex = i;
        targetOffsetMs = _currentPosition.inMilliseconds - accumulatedMs;
        break;
      }
      accumulatedMs += dur;
    }

    if (targetClipIndex >= _videoClipsData.length && _videoClipsData.isNotEmpty) {
      targetClipIndex = _videoClipsData.length - 1;
    }

    final clip = _videoClipsData.isNotEmpty ? _videoClipsData[targetClipIndex] : null;
    final bool isClipVideo = clip != null
        ? ((clip['isVideo'] ?? _isActuallyVideo) == true)
        : _isActuallyVideo;
    final int totalSegments = _videoClipsData.isNotEmpty ? _videoClipsData.length : 1;
    final int musicOffset = widget.trimStartMs;
    final int musicPos = musicOffset + _currentPosition.inMilliseconds;

    if (targetClipIndex != _currentPlayingClipIndex || force) {
      _currentPlayingClipIndex = targetClipIndex;

      debugPrint('''
==================== TIMELINE DIAGNOSTICS ====================
[MASTER POSITION] : ${_currentPosition.inMilliseconds} ms / ${_totalDuration.inMilliseconds} ms
[MUSIC POSITION]  : $musicPos ms
[MUSIC OFFSET]    : $musicOffset ms
[CURRENT SEGMENT] : Segment #$targetClipIndex / $totalSegments (${isClipVideo ? 'Video' : 'Image'})
[TOTAL SEGMENTS]  : $totalSegments
[LOOP COUNT]      : $_loopCount
==============================================================
''');

      if (isClipVideo) {
        int clipTrimStart = 0;
        final segPath = _segmentPlayer.getSegmentPath(targetClipIndex);
        final rawPath = clip?['mediaPath']?.toString();
        if (segPath == rawPath || (segPath != null && !segPath.contains('cache'))) {
          clipTrimStart = (clip?['trimStartMs'] as num?)?.toInt() ?? 0;
        }
        final double clipSpeed = (clip?['speed'] as num?)?.toDouble() ?? 1.0;
        final actualOffset = clipTrimStart + (targetOffsetMs * (clipSpeed > 0 ? clipSpeed : 1.0)).round();
        _segmentPlayer.seekToSegmentAndOffset(
          targetClipIndex,
          actualOffset,
          globalTargetMs: _currentPosition.inMilliseconds,
          isManualSeek: force,
        );
      } else {
        _segmentPlayer.deactivateForImage(targetClipIndex);
      }
    } else if (isClipVideo && _isPlaying && !_isWaitingForNextPortion && !_isCompleted) {
      final ctrl = _segmentPlayer.activeController;
      if (ctrl != null && ctrl.value.isInitialized && !ctrl.value.isPlaying && !ctrl.value.isBuffering) {
        ctrl.play().catchError((_) {});
      }
    }
  }

  void _startProgressTimer() {
    _lastTimerTick = DateTime.now();
    _progressTimer = Timer.periodic(const Duration(milliseconds: 30), (timer) {
      if (!mounted || _isDisposed) {
        timer.cancel();
        return;
      }
      if (!_isPlaying) {
        _lastTimerTick = null;
        return;
      }

      final now = DateTime.now();
      final int elapsedMs = _lastTimerTick != null ? now.difference(_lastTimerTick!).inMilliseconds : 30;
      _lastTimerTick = now;

      final int totalMs = _totalDuration.inMilliseconds;
      if (totalMs <= 0) return;

      final int nextMs = _currentPosition.inMilliseconds + elapsedMs;

      if (nextMs >= totalMs) {
        debugPrint('[ReelPreviewLogcat] 🔁 Reached total reel duration ($totalMs ms). Seamlessly looping to 0:00...');
        _currentPosition = Duration.zero;
        _resetAndPlayAudio();
        _currentPlayingClipIndex = -1;
        _syncTimelinePlayback(force: true);
        _updatePreviewTransition(_currentPosition);
        setState(() {});
        return;
      }

      _currentPosition = Duration(milliseconds: nextMs);
      _syncTimelinePlayback();
      _syncAudioTracks();
      _updatePreviewTransition(_currentPosition);
      setState(() {});
    });
  }

  bool _isShowingToast = false;
  void _showPreparingToast() {
    if (_isShowingToast || !mounted) return;
    _isShowingToast = true;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
            ),
            SizedBox(width: 12),
            Text('Preparing remaining video... please wait', style: TextStyle(color: Colors.white, fontSize: 13)),
          ],
        ),
        backgroundColor: const Color(0xFF262626),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
    Future.delayed(const Duration(seconds: 2), () {
      _isShowingToast = false;
    });
  }

  void _handleSeek(double localX, double totalWidth) {
    if (totalWidth <= 0 || _totalDuration.inMilliseconds <= 0) return;
    const double handleW = 14.0;
    final double rawFraction = totalWidth > (handleW * 2)
        ? ((localX - handleW) / (totalWidth - (handleW * 2))).clamp(0.0, 1.0)
        : (localX / totalWidth).clamp(0.0, 1.0);
    int targetGlobalMs = (rawFraction * _totalDuration.inMilliseconds).round();

    debugPrint('[ReelPreviewLogcat] 👆 User sought to: $targetGlobalMs ms / ${_totalDuration.inMilliseconds} ms');

    // Calculate max prepared duration
    int maxPreparedMs = _totalDuration.inMilliseconds;
    if (_isActuallyVideo) {
      final isMasterReady = _segmentPlayer.masterVideoPath != null && File(_segmentPlayer.masterVideoPath!).existsSync();
      if (!isMasterReady) {
        int preparedMs = 0;
        for (int i = 0; i < _videoClipsData.length; i++) {
          if (_isClipReady(i)) {
            preparedMs += _getClipDurationMs(i);
          } else {
            break;
          }
        }
        if (preparedMs == 0 && _videoClipsData.isNotEmpty) {
          preparedMs = _getClipDurationMs(0);
        }
        maxPreparedMs = preparedMs.clamp(0, _totalDuration.inMilliseconds);
      }
    }

    if (targetGlobalMs > maxPreparedMs) {
      targetGlobalMs = maxPreparedMs;
      _showPreparingToast();
    }

    _currentPosition = Duration(milliseconds: targetGlobalMs);
    _audioPlayingClips.clear();
    _audioLoadingClips.clear();
    _syncTimelinePlayback(force: true);
    _syncAudioTracks();
    _updatePreviewTransition(_currentPosition);

    setState(() {});
  }

  Widget _buildCustomSeekBar(BuildContext context) {
    final double totalMs = _totalDuration.inMilliseconds.toDouble();
    if (totalMs <= 0) return const SizedBox.shrink();

    final List<Map<String, dynamic>> clips = _videoClipsData.isNotEmpty
        ? _videoClipsData
        : [
            {
              'sourceDurationMs': _totalDuration.inMilliseconds,
              'trimStartMs': 0,
              'trimEndMs': _totalDuration.inMilliseconds,
              'speed': 1.0,
              'mediaPath': widget.mediaPath,
              'thumbnailBytes': null,
            }
          ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final double totalWidth = constraints.maxWidth;
        if (totalWidth <= 0) return const SizedBox.shrink();

        int totalClipsDurationMs = 0;
        final List<int> clipDurations = [];
        final List<int> clipStartOffsets = [];

        for (int i = 0; i < clips.length; i++) {
          final dur = _getClipDurationMs(i);
          clipStartOffsets.add(totalClipsDurationMs);
          clipDurations.add(dur);
          totalClipsDurationMs += dur;
        }

        if (totalClipsDurationMs <= 0) totalClipsDurationMs = 1000;

        const double handleW = 14.0;
        final double trackWidth = (totalWidth - (handleW * 2)).clamp(10.0, totalWidth);

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragDown: (details) => _handleSeek(details.localPosition.dx, totalWidth),
          onHorizontalDragUpdate: (details) => _handleSeek(details.localPosition.dx, totalWidth),
          onTapDown: (details) => _handleSeek(details.localPosition.dx, totalWidth),
          child: SizedBox(
            height: 50,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.centerLeft,
              children: [
                // 1. Base Track: Left Handle + Cards Row + Right Handle
                Row(
                  children: [
                    // Left End Handle [-]
                    Container(
                      width: handleW,
                      height: 48,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(8),
                          bottomLeft: Radius.circular(8),
                        ),
                      ),
                      child: Center(
                        child: Container(
                          width: 6,
                          height: 2,
                          decoration: BoxDecoration(
                            color: Colors.black87,
                            borderRadius: BorderRadius.circular(1),
                          ),
                        ),
                      ),
                    ),

                    // Cards for all clips side-by-side
                    Expanded(
                      child: Row(
                        children: [
                          for (int i = 0; i < clips.length; i++) ...[
                            () {
                              final clip = clips[i];
                              final clipDurMs = clipDurations[i];
                              final clipStartMs = clipStartOffsets[i];
                              final clipEndMs = clipStartMs + clipDurMs;

                              final bool isPrepared = _isClipReady(i);
                              final double clipSec = (clipDurMs / 1000.0);

                              // Calculate progress within this specific clip
                              final int currentMs = _currentPosition.inMilliseconds;
                              double clipProgress = 0.0;
                              if (currentMs >= clipEndMs) {
                                clipProgress = 1.0;
                              } else if (currentMs > clipStartMs) {
                                clipProgress = ((currentMs - clipStartMs) / clipDurMs).clamp(0.0, 1.0);
                              }

                              // Thumbnail image widget
                              Widget thumbWidget;
                              final rawBytes = clip['thumbnailBytes'];
                              if (rawBytes is Uint8List && rawBytes.isNotEmpty) {
                                thumbWidget = Image.memory(
                                  rawBytes,
                                  fit: BoxFit.cover,
                                  width: double.infinity,
                                  height: double.infinity,
                                );
                              } else {
                                final p = clip['mediaPath']?.toString() ?? clip['mockUrl']?.toString() ?? '';
                                final pLower = p.toLowerCase();
                                final bool isPhoto = p.isNotEmpty &&
                                    (pLower.endsWith('.jpg') ||
                                     pLower.endsWith('.jpeg') ||
                                     pLower.endsWith('.png') ||
                                     pLower.endsWith('.webp') ||
                                     pLower.endsWith('.heic'));
                                if (isPhoto && File(p).existsSync()) {
                                  thumbWidget = Image.file(
                                    File(p),
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    height: double.infinity,
                                  );
                                } else if (p.startsWith('http')) {
                                  thumbWidget = Image.network(
                                    p,
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    height: double.infinity,
                                  );
                                } else {
                                  thumbWidget = Container(
                                    color: const Color(0xFF1E1E1E),
                                    child: const Center(
                                      child: Icon(Icons.videocam_outlined, color: Colors.white38, size: 20),
                                    ),
                                  );
                                }
                              }

                              return Expanded(
                                flex: (clipDurMs > 0 ? clipDurMs : 1000),
                                child: Container(
                                  height: 48,
                                  margin: const EdgeInsets.symmetric(horizontal: 1.0),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: Colors.white24, width: 1.2),
                                    color: const Color(0xFF1C1C1E),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Opacity(
                                        opacity: isPrepared ? 1.0 : 0.45,
                                        child: thumbWidget,
                                      ),
                                      if (!isPrepared)
                                        Container(
                                          color: Colors.black45,
                                          child: const Center(
                                            child: SizedBox(
                                              width: 14,
                                              height: 14,
                                              child: CircularProgressIndicator(strokeWidth: 1.5, color: Colors.white70),
                                            ),
                                          ),
                                        ),
                                      if (clipProgress > 0.0)
                                        FractionallySizedBox(
                                          alignment: Alignment.centerLeft,
                                          widthFactor: clipProgress,
                                          child: Container(
                                            color: Colors.white.withOpacity(0.35),
                                          ),
                                        ),
                                      Positioned(
                                        top: 3,
                                        left: 3,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: Colors.black.withOpacity(0.75),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            '${clipSec.toStringAsFixed(1)}s',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.bold,
                                              letterSpacing: -0.2,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }(),
                          ],
                        ],
                      ),
                    ),

                    // Right End Handle [-]
                    Container(
                      width: handleW,
                      height: 48,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.only(
                          topRight: Radius.circular(8),
                          bottomRight: Radius.circular(8),
                        ),
                      ),
                      child: Center(
                        child: Container(
                          width: 6,
                          height: 2,
                          decoration: BoxDecoration(
                            color: Colors.black87,
                            borderRadius: BorderRadius.circular(1),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                // 2. Seam Transition Badges & Dividers (Overlaid at exact boundaries between handles)
                for (int i = 1; i < clips.length; i++) ...[
                  () {
                    final double seamFraction = (clipStartOffsets[i] / totalClipsDurationMs).clamp(0.0, 1.0);
                    final double seamX = handleW + (seamFraction * trackWidth);
                    final clip = clips[i];
                    final int? tIndex = clip['transitionType'] as int?;
                    final bool hasTransition = tIndex != null &&
                        tIndex > 0 &&
                        tIndex < TransitionType.values.length &&
                        TransitionType.values[tIndex] != TransitionType.none;

                    if (hasTransition) {
                      final meta = kAvailableTransitions.firstWhere(
                        (m) => m.type == TransitionType.values[tIndex],
                        orElse: () => TransitionEffectMeta(
                          type: TransitionType.values[tIndex],
                          name: 'Transition',
                          icon: Icons.all_out_rounded,
                          gradientColors: const [Color(0xFF8E2DE2), Color(0xFF4A00E0)],
                        ),
                      );

                      return Positioned(
                        left: (seamX - 13.0).clamp(0.0, totalWidth - 26.0),
                        top: 12.0, // Vertically centered on the 48/50px track
                        width: 26,
                        height: 26,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: meta.gradientColors,
                            ),
                            border: Border.all(color: Colors.white, width: 2.0),
                            boxShadow: [
                              BoxShadow(
                                color: meta.gradientColors.first.withOpacity(0.55),
                                blurRadius: 6,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          child: Center(
                            child: Icon(
                              meta.icon,
                              color: Colors.white,
                              size: 13,
                            ),
                          ),
                        ),
                      );
                    } else {
                      return Positioned(
                        left: (seamX - 11.0).clamp(0.0, totalWidth - 22.0),
                        top: 13.0,
                        width: 22,
                        height: 22,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(6),
                            boxShadow: const [
                              BoxShadow(
                                color: Colors.black38,
                                blurRadius: 4,
                                spreadRadius: 0.5,
                              ),
                            ],
                          ),
                          child: Center(
                            child: Container(
                              width: 2,
                              height: 10,
                              decoration: BoxDecoration(
                                color: Colors.black,
                                borderRadius: BorderRadius.circular(1),
                              ),
                            ),
                          ),
                        ),
                      );
                    }
                  }(),
                ],

                // 3. Scrubbing Playhead Indicator Bar
                () {
                  final double playheadFrac = totalClipsDurationMs > 0
                      ? (_currentPosition.inMilliseconds / totalClipsDurationMs).clamp(0.0, 1.0)
                      : 0.0;
                  final double playheadX = handleW + (playheadFrac * trackWidth);
                  return Positioned(
                    left: (playheadX - 1.5).clamp(0.0, totalWidth - 3.0),
                    top: 0,
                    bottom: 0,
                    width: 3.0,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(1.5),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.6),
                            blurRadius: 3,
                          ),
                        ],
                      ),
                    ),
                  );
                }(),
              ],
            ),
          ),
        );
      },
    );
  }

  void _startHideControlsTimer() {
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _isPlaying) {
        setState(() {
          _showControls = false;
        });
      }
    });
  }

  void _togglePlayback() {
    if (_isCompleted) {
      debugPrint('[ReelPreviewLogcat] Restarting completed reel playback from 0:00');
      _isCompleted = false;
      _isPlaying = true;
      _currentPosition = Duration.zero;
      _isWaitingForNextPortion = false;
      _waitingPortionIndex = -1;
      setState(() {
        _showControls = true;
      });

      if (_isActuallyVideo) {
        _segmentPlayer.seekToSegmentAndOffset(0, 0, globalTargetMs: 0);
        _segmentPlayer.play();
      }

      _resetAndPlayAudio();
      _startHideControlsTimer();
      return;
    }

    final nextState = !_isPlaying;
    debugPrint('[ReelPreviewLogcat] _togglePlayback pressed -> nextState: $nextState');
    setState(() {
      _isPlaying = nextState;
      _showControls = true;
    });

    final currentClip = (_currentPlayingClipIndex >= 0 && _currentPlayingClipIndex < _videoClipsData.length)
        ? _videoClipsData[_currentPlayingClipIndex]
        : null;
    final bool isCurrentVideo = currentClip != null
        ? ((currentClip['isVideo'] ?? _isActuallyVideo) == true)
        : _isActuallyVideo;

    if (nextState) {
      if (isCurrentVideo) {
        _segmentPlayer.play();
      }
      if (!_isWaitingForNextPortion) {
        _lastTimerTick = DateTime.now();
        _audioPlayingClips.clear();
        _audioLoadingClips.clear();
        _syncAudioTracks();
      }
      _startHideControlsTimer();
    } else {
      _audioPlayingClips.clear();
      _audioLoadingClips.clear();
      _previewAudioPlayer?.pause().catchError((_) {});
      for (final p in _audioPlayersList) {
        p.pause().catchError((_) {});
      }
      _hideControlsTimer?.cancel();
    }
  }

  Future<void> _stopPlayback() async {
    debugPrint('[ReelPreviewLogcat] _stopPlayback requested');
    try {
      _segmentPlayer.pause();
      _previewAudioPlayer?.pause().catchError((_) {});
      _previewAudioPlayer?.stop().catchError((_) {});
      for (final p in _audioPlayersList) {
        p.pause().catchError((_) {});
        p.stop().catchError((_) {});
      }
    } catch (e) {
      debugPrint('[ReelPreviewLogcat] _stopPlayback error: $e');
    }
  }

  @override
  void dispose() {
    debugPrint('[ReelPreviewLogcat] ReelVideoPreviewScreen.dispose');
    _isDisposed = true;
    _progressTimer?.cancel();
    _hideControlsTimer?.cancel();

    try {
      RenderManager.instance.readySegmentsNotifier.removeListener(_onSegmentsReadyUpdated);
      RenderManager.instance.statusNotifier.removeListener(_onSegmentsReadyUpdated);
    } catch (_) {}

    for (final sub in _audioSubscriptions) {
      try {
        sub.cancel();
      } catch (_) {}
    }
    _audioSubscriptions.clear();

    try {
      _segmentPlayer.dispose();
    } catch (_) {}

    if (_previewAudioPlayer != null) {
      final p = _previewAudioPlayer!;
      _previewAudioPlayer = null;
      p.stop().catchError((_) {}).whenComplete(() {
        p.dispose().catchError((_) {});
      });
    }

    for (final p in _audioPlayersList) {
      p.stop().catchError((_) {}).whenComplete(() {
        p.dispose().catchError((_) {});
      });
    }
    _audioPlayersList.clear();

    super.dispose();
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  ColorFilter? _getFilterByName(String? name) {
    if (name == null || name == 'Normal' || name == 'No effect') return null;
    final n = name.toLowerCase();
    if (n.contains('aqua') || n.contains('glitter')) {
      return const ColorFilter.mode(Color(0x4400BFFF), BlendMode.color);
    } else if (n.contains('tiny') || n.contains('army')) {
      return const ColorFilter.mode(Color(0x330000FF), BlendMode.color);
    } else if (n.contains('fisheye')) {
      return const ColorFilter.mode(Color(0x3300E5FF), BlendMode.color);
    } else if (n.contains('bloom')) {
      return const ColorFilter.mode(Color(0x44FF1493), BlendMode.color);
    } else if (n.contains('black') || n.contains('mono') || n.contains('bw')) {
      return const ColorFilter.matrix(<double>[
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.0,  0.0,  0.0,  1.0, 0.0,
      ]);
    } else if (n.contains('dazzling') || n.contains('sepia') || n.contains('warm') || n.contains('classic')) {
      return const ColorFilter.matrix(<double>[
        0.393, 0.769, 0.189, 0.0, 0.0,
        0.349, 0.686, 0.168, 0.0, 0.0,
        0.272, 0.534, 0.131, 0.0, 0.0,
        0.0,   0.0,   0.0,   1.0, 0.0,
      ]);
    } else if (n.contains('summer') || n.contains('sun')) {
      return const ColorFilter.mode(Color(0x33FFA500), BlendMode.color);
    } else if (n.contains('twilight')) {
      return const ColorFilter.mode(Color(0x444B0082), BlendMode.color);
    } else if (n.contains('idyllic')) {
      return const ColorFilter.mode(Color(0x33FFB6C1), BlendMode.color);
    } else if (n.contains('flame') || n.contains('fire')) {
      return const ColorFilter.mode(Color(0x33FF4500), BlendMode.color);
    } else if (n.contains('vintage')) {
      return const ColorFilter.matrix(<double>[
        0.9, 0.0, 0.0, 0.0, 0.0,
        0.0, 0.8, 0.0, 0.0, 0.0,
        0.0, 0.0, 0.5, 0.0, 0.0,
        0.0, 0.0, 0.0, 1.0, 0.0,
      ]);
    } else if (n.contains('neon')) {
      return const ColorFilter.mode(Color(0x3300FFFF), BlendMode.color);
    } else if (n.contains('cyberpunk')) {
      return const ColorFilter.mode(Color(0x339400D3), BlendMode.color);
    } else if (n.contains('golden')) {
      return const ColorFilter.mode(Color(0x33FF8C00), BlendMode.color);
    }
    return const ColorFilter.matrix(<double>[
      0.393, 0.769, 0.189, 0.0, 0.0,
      0.349, 0.686, 0.168, 0.0, 0.0,
      0.272, 0.534, 0.131, 0.0, 0.0,
      0.0,   0.0,   0.0,   1.0, 0.0,
    ]);
  }

  List<Map<String, dynamic>> getActiveTextClips(Duration position) {
    return getActiveTextClipsFromList(widget.textClips, position, screen: 'PREVIEW', mode: 'VIDEO_PREVIEW');
  }

  Widget _buildActiveTextOverlay(Map<String, dynamic> tc, double parentWidth, double parentHeight) {
    return ReelTextOverlayWidget(
      clipData: tc,
      parentWidth: parentWidth,
      parentHeight: parentHeight,
    );
  }

  void _updatePreviewTransition(Duration pos) {
    if (_segmentPlayer.isMasterActive || _videoClipsData.length <= 1) {
      _previewTransitionType = null;
      _previewTransitionProgress = 0.0;
      _previewTargetClip = null;
      _previewTargetClipIndex = -1;
      return;
    }

    int accumulatedMs = 0;
    int currentClipIndex = 0;
    int offsetInClipMs = pos.inMilliseconds;

    for (int i = 0; i < _videoClipsData.length; i++) {
      final dur = _getClipDurationMs(i);
      if (pos.inMilliseconds < accumulatedMs + dur) {
        currentClipIndex = i;
        offsetInClipMs = pos.inMilliseconds - accumulatedMs;
        break;
      }
      accumulatedMs += dur;
    }

    if (currentClipIndex >= _videoClipsData.length - 1) {
      _previewTransitionType = null;
      _previewTransitionProgress = 0.0;
      _previewTargetClip = null;
      _previewTargetClipIndex = -1;
      return;
    }

    final curClipDur = _getClipDurationMs(currentClipIndex);
    final msRemaining = curClipDur - offsetInClipMs;

    final nextClipIndex = currentClipIndex + 1;
    final nextClip = _videoClipsData[nextClipIndex];

    final int nextTrimStart = (nextClip['trimStartMs'] as num?)?.toInt() ?? 0;
    if (msRemaining <= 1500 && msRemaining > 0 && (nextClip['isVideo'] ?? true) == true) {
      _segmentPlayer.preloadSegment(nextClipIndex, trimStartMs: nextTrimStart);
    }

    // Warm-start upcoming video decoder 140ms before clip boundary so it is already decoding frames at 0ms
    if (_isPlaying && (nextClip['isVideo'] ?? true) == true && msRemaining <= 140 && msRemaining > 0) {
      final preCtrl = _segmentPlayer.preloadedController;
      final preIdx = _segmentPlayer.preloadedSegmentIndex;
      final activeCtrl = _segmentPlayer.activeController;
      final activeIdx = _segmentPlayer.activeSegmentIndex;
      final nextSegPath = _segmentPlayer.getSegmentPath(nextClipIndex);
      if (preCtrl != null && preCtrl.value.isInitialized && preIdx == nextClipIndex && !preCtrl.value.isPlaying) {
        preCtrl.play();
      } else if (activeCtrl != null &&
          activeCtrl.value.isInitialized &&
          !activeCtrl.value.isPlaying &&
          (activeIdx == nextClipIndex ||
              (activeIdx >= 0 && nextSegPath != null && _segmentPlayer.getSegmentPath(activeIdx) == nextSegPath))) {
        activeCtrl.play();
      }
    }

    final int? tIndex = nextClip['transitionType'] as int?;
    final double? tDurSec = (nextClip['transitionDuration'] as num?)?.toDouble();

    if (tIndex != null && tIndex > 0 && tIndex < TransitionType.values.length) {
      final tType = TransitionType.values[tIndex];
      if (tType != TransitionType.none) {
        final double nextDur = _getClipDurationMs(nextClipIndex).toDouble();
        final double maxAllowed = math.min(curClipDur.toDouble(), nextDur) * 0.8 / 1000.0;
        final double effectiveDurSec = (tDurSec ?? 0.5).clamp(0.1, math.max(0.1, maxAllowed));
        final double transDurMs = effectiveDurSec * 1000.0;

        if (msRemaining <= transDurMs && msRemaining > 0) {
          _previewTransitionType = tType;
          _previewTransitionProgress = (1.0 - (msRemaining / transDurMs)).clamp(0.0, 1.0);
          _previewTargetClip = nextClip;
          _previewTargetClipIndex = nextClipIndex;
          return;
        } else if (msRemaining <= 0 && msRemaining >= -120) {
          // Hold transition overlay at 1.0 across controller swap to eliminate black frame / flicker
          _previewTransitionType = tType;
          _previewTransitionProgress = 1.0;
          _previewTargetClip = nextClip;
          _previewTargetClipIndex = nextClipIndex;
          return;
        }
      }
    }

    _previewTransitionType = null;
    _previewTransitionProgress = 0.0;
    _previewTargetClip = null;
    _previewTargetClipIndex = -1;
  }

  Widget _buildPreviewTransitionTargetWidget(Map<String, dynamic> clip, int clipIndex) {
    final bool isFitMode = clip['isFitMode'] != false;
    final String rawPath = (clip['mediaPath'] ?? clip['mockUrl'] ?? '').toString();
    final String path = rawPath.startsWith('file://') ? rawPath.substring(7) : rawPath;
    final String pathLower = path.toLowerCase();
    final bool isPhoto = path.isNotEmpty &&
        (pathLower.endsWith('.jpg') ||
         pathLower.endsWith('.jpeg') ||
         pathLower.endsWith('.png') ||
         pathLower.endsWith('.webp') ||
         pathLower.endsWith('.heic') ||
         pathLower.endsWith('.heif'));
    final bool isVideo = !isPhoto && (clip['isVideo'] ?? true) == true;

    Widget targetWidget;
    bool isTargetCachedSegment = false;

    if (isVideo) {
      final preloadedCtrl = _segmentPlayer.preloadedController;
      final preloadedIdx = _segmentPlayer.preloadedSegmentIndex;
      final activeCtrl = _segmentPlayer.activeController;
      final activeIdx = _segmentPlayer.activeSegmentIndex;
      final segPath = _segmentPlayer.getSegmentPath(clipIndex);
      isTargetCachedSegment = segPath != null && segPath.contains('render_cache');

      final bool isSameVideoAsActive = activeCtrl != null &&
          activeCtrl.value.isInitialized &&
          (activeIdx == clipIndex ||
              (activeIdx >= 0 && segPath != null && _segmentPlayer.getSegmentPath(activeIdx) == segPath));

      if (preloadedCtrl != null && preloadedCtrl.value.isInitialized && preloadedIdx == clipIndex) {
        final double ar = preloadedCtrl.value.aspectRatio > 0 ? preloadedCtrl.value.aspectRatio : (9 / 16);
        targetWidget = FittedBox(
          fit: isFitMode ? BoxFit.contain : BoxFit.cover,
          child: SizedBox(
            width: 1000,
            height: 1000 / ar,
            child: VideoPlayer(preloadedCtrl),
          ),
        );
      } else if (isSameVideoAsActive) {
        final double ar = activeCtrl.value.aspectRatio > 0 ? activeCtrl.value.aspectRatio : (9 / 16);
        targetWidget = FittedBox(
          fit: isFitMode ? BoxFit.contain : BoxFit.cover,
          child: SizedBox(
            width: 1000,
            height: 1000 / ar,
            child: VideoPlayer(activeCtrl),
          ),
        );
      } else if (clip['thumbnailBytes'] != null && (clip['thumbnailBytes'] as Uint8List).isNotEmpty) {
        isTargetCachedSegment = false;
        targetWidget = Image.memory(
          clip['thumbnailBytes'] as Uint8List,
          fit: isFitMode ? BoxFit.contain : BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        );
      } else if (path.isNotEmpty && File(path).existsSync()) {
        targetWidget = Container(
          color: const Color(0xFF1E1E1E),
          child: const Center(
            child: Icon(Icons.videocam_outlined, color: Colors.white38, size: 24),
          ),
        );
      } else {
        targetWidget = Container(color: Colors.black);
      }
    } else {
      if (path.startsWith('http')) {
        targetWidget = Image.network(
          path,
          fit: isFitMode ? BoxFit.contain : BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        );
      } else if (path.isNotEmpty && File(path).existsSync()) {
        targetWidget = Image.file(
          File(path),
          fit: isFitMode ? BoxFit.contain : BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        );
      } else if (clip['thumbnailBytes'] != null && (clip['thumbnailBytes'] as Uint8List).isNotEmpty) {
        targetWidget = Image.memory(
          clip['thumbnailBytes'] as Uint8List,
          fit: isFitMode ? BoxFit.contain : BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        );
      } else {
        targetWidget = Container(color: Colors.black);
      }
    }

    if (!isTargetCachedSegment) {
      final String? filterName = clip['filterName']?.toString() ?? widget.filterName;
      final filter = _getFilterByName(filterName);
      if (filter != null) {
        targetWidget = ColorFiltered(colorFilter: filter, child: targetWidget);
      }

      final double clipScale = (clip['scale'] as num?)?.toDouble() ?? 1.0;
      final double clipRotation = (clip['rotation'] as num?)?.toDouble() ?? 0.0;
      final double clipOffsetX = (clip['offsetX'] as num?)?.toDouble() ?? 0.0;
      final double clipOffsetY = (clip['offsetY'] as num?)?.toDouble() ?? 0.0;

      if (clipScale != 1.0 || clipRotation != 0.0 || clipOffsetX != 0.0 || clipOffsetY != 0.0) {
        targetWidget = Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..translate(clipOffsetX, clipOffsetY)
            ..rotateZ(clipRotation)
            ..scale(clipScale),
          child: SizedBox.expand(child: targetWidget),
        );
      } else {
        targetWidget = SizedBox.expand(child: targetWidget);
      }
    } else {
      targetWidget = SizedBox.expand(child: targetWidget);
    }

    return targetWidget;
  }

  Widget _buildPreviewTransitionOverlayWidget(TransitionType type, double progress, Map<String, dynamic> targetClip, int clipIndex) {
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
                child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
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
              child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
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
                child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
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
              child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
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
              child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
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
              child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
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
              child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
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
                _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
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
              child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
            ),
          ],
        );
      case TransitionType.fadeToBlack:
        final double opacity = progress < 0.5 ? (progress * 2.0) : ((1.0 - progress) * 2.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            if (progress >= 0.5) _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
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
            if (progress >= 0.5) _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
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
              child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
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
              child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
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
              child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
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
              child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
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
                child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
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
                child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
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
              child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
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
                  child: _buildPreviewTransitionTargetWidget(targetClip, clipIndex),
                ),
              ),
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    Map<String, dynamic>? activeClip;
    int activeClipIndex = 0;
    int accumulatedMs = 0;
    for (int i = 0; i < _videoClipsData.length; i++) {
      final dur = _getClipDurationMs(i);
      if (_currentPosition.inMilliseconds < accumulatedMs + dur) {
        activeClip = _videoClipsData[i];
        activeClipIndex = i;
        break;
      }
      accumulatedMs += dur;
    }
    if (activeClip == null && _videoClipsData.isNotEmpty) {
      activeClip = _videoClipsData.last;
      activeClipIndex = _videoClipsData.length - 1;
    }

    final bool isFitMode = activeClip != null ? (activeClip['isFitMode'] != false) : true;
    final activeFilterName = activeClip?['filterName'] ?? widget.filterName;

    final bool isCurrentClipVideo = activeClip != null
        ? ((activeClip['isVideo'] ?? _isActuallyVideo) == true)
        : _isActuallyVideo;
    final bool isMasterActive = _segmentPlayer.isMasterActive;
    final bool shouldShowVideoPlayer = isMasterActive || isCurrentClipVideo;
    final String? activeSegmentPath = shouldShowVideoPlayer ? _segmentPlayer.getSegmentPath(activeClipIndex) : null;
    final bool isClipAlreadyRendered = isMasterActive || (activeSegmentPath != null && activeSegmentPath.contains('render_cache'));

    Widget mediaWidget;
    if (shouldShowVideoPlayer) {
      mediaWidget = ValueListenableBuilder<VideoPlayerController?>(
        valueListenable: _segmentPlayer.activeControllerNotifier,
        builder: (context, activeCtrl, _) {
          if (activeCtrl != null && activeCtrl.value.isInitialized) {
            final double ar = activeCtrl.value.aspectRatio > 0 ? activeCtrl.value.aspectRatio : (9 / 16);
            return FittedBox(
              fit: isFitMode ? BoxFit.contain : BoxFit.cover,
              child: SizedBox(
                width: 1000,
                height: 1000 / ar,
                child: VideoPlayer(activeCtrl),
              ),
            );
          }
          final thumbBytes = activeClip?['thumbnailBytes'] as Uint8List?;
          if (thumbBytes != null && thumbBytes.isNotEmpty) {
            return Image.memory(
              thumbBytes,
              fit: isFitMode ? BoxFit.contain : BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              errorBuilder: (_, err, __) => const Center(child: CircularProgressIndicator(color: Colors.white70)),
            );
          }
          return const Center(
            child: CircularProgressIndicator(color: Colors.white70),
          );
        },
      );
    } else {
      String? rawImagePath = activeClip?['mediaPath']?.toString() ?? activeClip?['mockUrl']?.toString();
      if (rawImagePath == null || rawImagePath.isEmpty) {
        rawImagePath = widget.mediaPath;
      }
      final String imagePath = rawImagePath.startsWith('file://') ? rawImagePath.substring(7) : rawImagePath;

      final thumbBytes = activeClip?['thumbnailBytes'] as Uint8List?;
      if (imagePath.startsWith('http')) {
        mediaWidget = Image.network(
          imagePath,
          fit: isFitMode ? BoxFit.contain : BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        );
      } else if (File(imagePath).existsSync()) {
        mediaWidget = Image.file(
          File(imagePath),
          fit: isFitMode ? BoxFit.contain : BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        );
      } else if (thumbBytes != null && thumbBytes.isNotEmpty) {
        mediaWidget = Image.memory(
          thumbBytes,
          fit: isFitMode ? BoxFit.contain : BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, err, __) => Container(color: Colors.black),
        );
      } else {
        mediaWidget = Container(color: Colors.black);
      }
    }

    if (!isClipAlreadyRendered) {
      final filter = _getFilterByName(activeFilterName);
      if (filter != null) {
        mediaWidget = ColorFiltered(
          colorFilter: filter,
          child: mediaWidget,
        );
      }

      final double clipScale = (activeClip?['scale'] as num?)?.toDouble() ?? 1.0;
      final double clipRotation = (activeClip?['rotation'] as num?)?.toDouble() ?? 0.0;
      final double clipOffsetX = (activeClip?['offsetX'] as num?)?.toDouble() ?? 0.0;
      final double clipOffsetY = (activeClip?['offsetY'] as num?)?.toDouble() ?? 0.0;

      if (clipScale != 1.0 || clipRotation != 0.0 || clipOffsetX != 0.0 || clipOffsetY != 0.0) {
        mediaWidget = Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..translate(clipOffsetX, clipOffsetY)
            ..rotateZ(clipRotation)
            ..scale(clipScale),
          child: SizedBox.expand(child: mediaWidget),
        );
      } else {
        mediaWidget = SizedBox.expand(child: mediaWidget);
      }
    } else {
      mediaWidget = SizedBox.expand(child: mediaWidget);
    }

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        _stopPlayback();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: GestureDetector(
          onTap: () {
            setState(() {
              _showControls = !_showControls;
            });
            if (_showControls && _isPlaying) {
              _startHideControlsTimer();
            }
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 1. Fullscreen / 9:16 Video Player
              Center(
                child: AspectRatio(
                  aspectRatio: 9 / 16,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final double pW = constraints.maxWidth;
                      final double pH = constraints.maxHeight;
                      final activeClips = getActiveTextClips(_currentPosition);

                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          Positioned.fill(child: Container(color: Colors.black)),
                          mediaWidget,

                          // Smooth Transition Overlay between clips
                          if (_previewTransitionType != null && _previewTargetClip != null && _previewTransitionProgress > 0.0 && !_segmentPlayer.isMasterActive)
                            Positioned.fill(
                              child: IgnorePointer(
                                child: _buildPreviewTransitionOverlayWidget(
                                  _previewTransitionType!,
                                  _previewTransitionProgress,
                                  _previewTargetClip!,
                                  _previewTargetClipIndex,
                                ),
                              ),
                            ),

                          // Text Clips Overlay strictly based on current video playback position!
                          for (final tc in activeClips)
                            _buildActiveTextOverlay(tc, pW, pH),

                          // Stickers Overlay
                          if (widget.stickers != null && widget.stickers!.isNotEmpty)
                            for (int i = 0; i < widget.stickers!.length; i++)
                              Positioned(
                                left: (widget.stickerPositions != null && i < widget.stickerPositions!.length)
                                    ? ((widget.stickerPositions![i]['dx'] ?? 150.0) * (pW / 360.0))
                                    : (30.0 + (i * 24)),
                                top: (widget.stickerPositions != null && i < widget.stickerPositions!.length)
                                    ? ((widget.stickerPositions![i]['dy'] ?? 250.0) * (pH / 640.0))
                                    : (80.0 + (i * 24)),
                                child: Transform(
                                  alignment: Alignment.center,
                                  transform: Matrix4.identity()
                                    ..rotateZ((widget.stickerRotations != null && i < widget.stickerRotations!.length) ? widget.stickerRotations![i] : 0.0)
                                    ..scale((widget.stickerScales != null && i < widget.stickerScales!.length) ? widget.stickerScales![i] : 1.0),
                                  child: Text(
                                    widget.stickers![i],
                                    style: const TextStyle(fontSize: 48),
                                  ),
                                ),
                              ),
                        ],
                      );
                    },
                  ),
                ),
              ),

              // 2. Play/Pause Big Center Button when tapped or paused
              Center(
                child: AnimatedOpacity(
                  opacity: (!_isPlaying || _showControls) ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 200),
                  child: GestureDetector(
                    onTap: _togglePlayback,
                    child: Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.55),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white24, width: 1.5),
                      ),
                      child: Icon(
                        _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 40,
                      ),
                    ),
                  ),
                ),
              ),

              // 3. Top Header Bar (Back button, Audio Chip)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: AnimatedOpacity(
                  opacity: _showControls ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 200),
                  child: Container(
                    padding: EdgeInsets.only(
                      top: MediaQuery.of(context).padding.top + 8,
                      left: 16,
                      right: 16,
                      bottom: 16,
                    ),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.black87, Colors.transparent],
                      ),
                    ),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: () async {
                            await _stopPlayback();
                            if (context.mounted) {
                              Navigator.pop(context);
                            }
                          },
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.5),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.arrow_back, color: Colors.white, size: 22),
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'Preview',
                          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const Spacer(),

                        // Audio Title Pill
                        if (widget.audioTitle != null && widget.audioTitle!.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.6),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.white24, width: 0.8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.music_note_rounded, color: Colors.white, size: 14),
                                const SizedBox(width: 6),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 120),
                                  child: Text(
                                    widget.audioTitle!,
                                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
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

              // 4. Bottom Controls Bar (Timeline scrubber, Timestamp) - ALWAYS VISIBLE
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Container(
                  padding: EdgeInsets.only(
                    left: 16,
                    right: 16,
                    bottom: MediaQuery.of(context).padding.bottom + 16,
                    top: 24,
                  ),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [Colors.black87, Colors.transparent],
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // YouTube-style Segmented Buffered Seek Bar
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: _buildCustomSeekBar(context),
                      ),
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _formatDuration(_currentPosition),
                              style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w500),
                            ),
                            Text(
                              _formatDuration(_totalDuration),
                              style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


