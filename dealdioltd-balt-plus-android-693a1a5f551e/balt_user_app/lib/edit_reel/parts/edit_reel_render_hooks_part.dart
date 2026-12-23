part of '../../edit_reel_screen.dart';

extension EditReelRenderHooksPart on _EditReelScreenState {
  void _setupRenderManagerHooks() {
    RenderManager.instance.rasterizeTextHook = (snap, w, h) {
      final clip = TextClip(
        id: snap.id,
        text: snap.text,
        startTime: snap.startTime,
        duration: snap.duration,
        color: Color(snap.colorValue),
        fontSize: snap.fontSize,
        position: snap.position,
        rotation: snap.rotation,
        scale: snap.scale,
        hasBackground: snap.hasBackground,
        fontFamily: snap.fontFamily,
        alignment: TextAlign.values[(snap.alignment).clamp(0, TextAlign.values.length - 1)],
        animation: snap.animation,
        effect: snap.effect,
        styledRanges: (snap.styledRanges is List<StyledTextRange>) ? (snap.styledRanges as List<StyledTextRange>) : [],
      );
      return _rasterizeTextClipToPng(clip, w, h);
    };

    RenderManager.instance.rasterizeEmojiHook = (snap, idx, w, h) {
      double parentWidth = 360.0;
      double parentHeight = 640.0;
      final RenderBox? renderBox = _previewContainerKey.currentContext?.findRenderObject() as RenderBox?;
      if (renderBox != null) {
        parentWidth = renderBox.size.width;
        parentHeight = renderBox.size.height;
      }
      return _rasterizeEmojiToPng(
        emoji: snap.emoji,
        videoWidth: w,
        videoHeight: h,
        parentWidth: parentWidth,
        parentHeight: parentHeight,
        position: snap.position,
        scale: snap.scale,
        rotation: snap.rotation,
        index: idx,
      );
    };
  }

  void _notifyRenderManager({bool immediate = false}) {
    if (_isDisposed) return;
    try {
      final List<VideoClipSnapshot> videoSnapshots = _videoClips.map((c) {
        return VideoClipSnapshot(
          id: c.id,
          mediaPath: c.mediaPath ?? widget.mediaPath ?? '',
          trimStart: c.trimStart,
          trimEnd: c.trimEnd,
          sourceDuration: c.sourceDuration,
          speed: c.speed,
          volume: c.volume,
          isFitMode: c.isFitMode,
          isVideo: c.isVideo,
          scale: c.scale != 1.0 ? c.scale : _videoScale,
          rotation: c.rotation != 0.0 ? c.rotation : _videoRotation,
          offset: c.offset != Offset.zero ? c.offset : _videoOffset,
          filterName: c.filterName ?? _selectedFilterName,
          transitionType: c.transition?.type.index,
          transitionDuration: c.transition?.durationSec,
        );
      }).toList();

      final List<AudioClipSnapshot> audioSnapshots = _audioClips.map((a) {
        return AudioClipSnapshot(
          id: a.id,
          path: a.localPath ?? a.audioUrl,
          startTime: a.startTime,
          duration: a.duration,
          trimStart: a.trimStart,
          volume: a.volume,
          isVoiceover: a.isVoiceover,
        );
      }).toList();

      final List<TextClipSnapshot> textSnapshots = _textClips.map((t) {
        return TextClipSnapshot(
          id: t.id,
          text: t.text,
          startTime: t.startTime,
          duration: t.duration,
          colorValue: t.color.value,
          fontSize: t.fontSize,
          position: t.position,
          rotation: t.rotation,
          scale: t.scale,
          hasBackground: t.hasBackground,
          fontFamily: t.fontFamily,
          alignment: t.alignment.index,
          animation: t.animation,
          effect: t.effect,
          styledRanges: t.styledRanges,
        );
      }).toList();

      final List<StickerSnapshot> stickerSnapshots = [];
      for (int i = 0; i < _selectedStickers.length; i++) {
        final emoji = _selectedStickers[i];
        final pos = i < _stickerPositions.length ? _stickerPositions[i] : Offset.zero;
        final scale = i < _stickerScales.length ? _stickerScales[i] : 1.0;
        final rot = i < _stickerRotations.length ? _stickerRotations[i] : 0.0;
        stickerSnapshots.add(StickerSnapshot(
          emoji: emoji,
          position: pos,
          scale: scale,
          rotation: rot,
        ));
      }

      final snapshot = EditorProjectSnapshot(
        projectId: 'reel_${widget.mediaPath?.hashCode ?? DateTime.now().millisecondsSinceEpoch}',
        version: 0,
        videoClips: videoSnapshots,
        audioClips: audioSnapshots,
        textClips: textSnapshots,
        stickers: stickerSnapshots,
        isMuted: _isMuted,
        globalFilter: _selectedFilterName,
        globalScale: _videoScale,
        globalRotation: _videoRotation,
        globalOffset: _videoOffset,
      );

      RenderManager.instance.notifyProjectChanged(snapshot, immediate: immediate);
    } catch (e) {
      debugPrint('LOGCAT_DEBUG_FOR_EDIT: [EditReelScreen] Error notifying RenderManager: $e');
    }
  }

  Future<String?> _getOrCreateCachedVideo(String url) async {
    if (url.isEmpty) return null;
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      if (File(url).existsSync()) return url;
      return null;
    }
    try {
      final tempDir = await getTemporaryDirectory();
      final hash = url.hashCode.abs().toString();
      final ext = url.toLowerCase().contains('.jpg') || url.toLowerCase().contains('.jpeg')
          ? 'jpg'
          : (url.toLowerCase().contains('.png') ? 'png' : 'mp4');
      final cachedFile = File('${tempDir.path}/cached_media_$hash.$ext');
      if (cachedFile.existsSync() && cachedFile.lengthSync() > 1000) {
        return cachedFile.path;
      }
      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
        await cachedFile.writeAsBytes(response.bodyBytes);
        return cachedFile.path;
      }
    } catch (e) {
      debugPrint('Error caching media from URL: $e');
    }
    return null;
  }

  VideoPlayerController? _createVideoController({String? mediaPath, String? mockUrl}) {
    final String? candidate = (mediaPath != null && mediaPath.isNotEmpty)
        ? mediaPath
        : (mockUrl != null && mockUrl.isNotEmpty ? mockUrl : null);

    if (candidate == null || candidate.isEmpty) return null;

    if (candidate.startsWith('http://') || candidate.startsWith('https://')) {
      return VideoPlayerController.networkUrl(
        Uri.parse(candidate),
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
    } else {
      final file = File(candidate);
      if (file.existsSync()) {
        return VideoPlayerController.file(
          file,
          videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
        );
      } else if (mockUrl != null && (mockUrl.startsWith('http://') || mockUrl.startsWith('https://'))) {
        return VideoPlayerController.networkUrl(
          Uri.parse(mockUrl),
          videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
        );
      } else {
        return VideoPlayerController.file(
          file,
          videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
        );
      }
    }
  }

  Future<Uint8List?> _generateThumbnail(String videoPath) async {
    try {
      final tempDir = Directory.systemTemp.path;
      final outPath = '$tempDir/thumb_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final cmd = '-y -i "$videoPath" -ss 00:00:00 -vframes 1 -f image2 "$outPath"';
      final session = await FFmpegKit.execute(cmd);
      final returnCode = await session.getReturnCode();
      if (returnCode != null && returnCode.isValueSuccess()) {
        final file = File(outPath);
        if (file.existsSync()) {
          final bytes = await file.readAsBytes();
          try {
            file.deleteSync();
          } catch (_) {}
          return bytes;
        }
      }
    } catch (e) {
      print('Error generating video thumbnail with FFmpeg: $e');
    }
    return null;
  }
}
