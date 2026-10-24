part of '../../edit_reel_screen.dart';

extension EditReelExportPart on _EditReelScreenState {
  Future<File> _rasterizeTextClipToPng(TextClip clip, double videoWidth, double videoHeight) async {
    final double scaleFactor = videoHeight / 640.0;
    final double paddingX = 8.0 * scaleFactor;
    final double paddingY = 4.0 * scaleFactor;

    // Layout the text matching the editor constraints scaled to video resolution
    final double maxTextWidth = (360.0 - 32.0) * scaleFactor; // matching parentWidth - 32 in UI
    final textColor = clip.hasBackground
        ? (clip.color == Colors.white || clip.color == Colors.yellow ? Colors.black : Colors.white)
        : clip.color;

    final baseStyle = _getTextStyle(
      clip.fontFamily,
      clip.fontSize * scaleFactor,
      textColor,
      effect: clip.effect,
    );

    final TextSpan span = clip.styledRanges.isNotEmpty
        ? _buildRichTextSpan(
            text: clip.text,
            baseStyle: baseStyle,
            styledRanges: clip.styledRanges,
            baseFontFamily: clip.fontFamily,
            globalEffect: clip.effect,
          )
        : TextSpan(
            text: clip.text,
            style: baseStyle,
          );

    final painter = TextPainter(
      text: span,
      textDirection: TextDirection.ltr,
      textAlign: clip.alignment,
    );
    painter.layout(maxWidth: maxTextWidth);

    final double boxWidth = painter.width + (paddingX * 2);
    final double boxHeight = painter.height + (paddingY * 2);

    final double posX = clip.position.dx * videoWidth;
    final double posY = clip.position.dy * videoHeight;

    final double centerX = posX + (boxWidth / 2);
    final double centerY = posY + (boxHeight / 2);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    canvas.save();
    canvas.translate(centerX, centerY);
    if (clip.rotation != 0.0) {
      canvas.rotate(clip.rotation);
    }
    if (clip.scale != 1.0) {
      canvas.scale(clip.scale);
    }
    canvas.translate(-boxWidth / 2, -boxHeight / 2);

    if (clip.hasBackground) {
      final bgPaint = Paint()
        ..color = clip.color == Colors.white || clip.color == Colors.yellow
            ? Colors.black.withOpacity(0.7)
            : clip.color
        ..style = PaintingStyle.fill;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, boxWidth, boxHeight),
          Radius.circular(6.0 * scaleFactor),
        ),
        bgPaint,
      );
    }

    painter.paint(canvas, Offset(paddingX, paddingY));
    canvas.restore();

    final picture = recorder.endRecording();
    final img = await picture.toImage(videoWidth.round(), videoHeight.round());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    final buffer = byteData != null ? byteData.buffer.asUint8List() : Uint8List(0);

    debugPrint('[TextRasterTrace] id=${clip.id} bytesLength=${buffer.length} isEmpty=${buffer.isEmpty}');

    final tempDir = await getTemporaryDirectory();
    final file = File('${tempDir.path}/text_${clip.id}.png');
    if (buffer.isNotEmpty) {
      await file.writeAsBytes(buffer);
    }

    return file;
  }

  Future<File> _rasterizeEmojiToPng({
    required String emoji,
    required double videoWidth,
    required double videoHeight,
    required double parentWidth,
    required double parentHeight,
    required Offset position,
    required double scale,
    required double rotation,
    required int index,
  }) async {
    final double posX = (position.dx / parentWidth) * videoWidth;
    final double posY = (position.dy / parentHeight) * videoHeight;
    final double scaleFactor = videoHeight / parentHeight;

    final List<String> emojisList = ['ðŸ”¥', 'âœ¨', 'ðŸ˜‚', 'ðŸ‘‘', 'ðŸ˜Ž', 'ðŸŽ‰', 'ðŸŒŸ', 'ðŸ’–', 'ðŸŽ¬', 'â˜•'];
    final bool isEmoji = emojisList.contains(emoji);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    if (isEmoji) {
      final double emojiSize = videoHeight * 0.08;
      final textPainter = TextPainter(
        text: TextSpan(
          text: emoji,
          style: TextStyle(
            fontSize: emojiSize,
            fontFamily: 'Noto Color Emoji',
          ),
        ),
        textDirection: TextDirection.ltr,
      );
      textPainter.layout();

      final double boxWidth = textPainter.width;
      final double boxHeight = textPainter.height;
      final double centerX = posX + (boxWidth / 2);
      final double centerY = posY + (boxHeight / 2);

      canvas.save();
      canvas.translate(centerX, centerY);
      if (rotation != 0.0) {
        canvas.rotate(rotation);
      }
      if (scale != 1.0) {
        canvas.scale(scale);
      }
      canvas.translate(-boxWidth / 2, -boxHeight / 2);
      textPainter.paint(canvas, Offset.zero);
      canvas.restore();
    } else {
      final double paddingOuter = 4.0 * scaleFactor;
      final double paddingInnerX = 14.0 * scaleFactor;
      final double paddingInnerY = 10.0 * scaleFactor;
      final double borderRadiusOuter = 16.0 * scaleFactor;
      final double borderRadiusInner = 12.0 * scaleFactor;

      String topHeader = "SPECIAL OFFER";
      String mainText = emoji;
      String footer = "LIMITED TIME OFFER";

      final upperText = emoji.toUpperCase();
      if (upperText.startsWith("BUY ") && upperText.contains(" GET ") && upperText.endsWith(" FREE")) {
        topHeader = upperText.substring(0, upperText.lastIndexOf(" FREE"));
        mainText = "FREE";
      } else if (upperText.startsWith("BUY ")) {
        topHeader = "BUY & SAVE";
        mainText = upperText;
      } else if (upperText.contains("MEAL DEAL") || upperText.contains("COMBO") || upperText.contains("FEAST") || upperText.contains("PACK") || upperText.contains("BUCKET") || upperText.contains("COMBO")) {
        topHeader = "COMBO DEAL";
        mainText = upperText;
      } else if (upperText.contains("OFF")) {
        topHeader = "DISCOUNT";
        mainText = upperText;
      } else if (upperText.contains("HAPPY HOUR")) {
        topHeader = "HAPPY HOUR";
        mainText = upperText;
      } else if (upperText.contains("LATE NIGHT")) {
        topHeader = "LATE NIGHT";
        mainText = upperText;
      } else if (upperText.contains("Â£") || upperText.contains("\$") || upperText.contains("FOR Â£") || upperText.contains("FOR \$") || upperText.contains("FROM ")) {
        topHeader = "BEST PRICE";
        mainText = upperText;
      } else if (upperText.startsWith("FREE ")) {
        topHeader = "FREE OFFER";
        mainText = upperText.substring(5);
      }

      final headerPainter = TextPainter(
        text: TextSpan(
          text: topHeader.toUpperCase(),
          style: TextStyle(
            color: Colors.white,
            fontSize: 10.0 * scaleFactor,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.2 * scaleFactor,
          ),
        ),
        textDirection: TextDirection.ltr,
      );
      headerPainter.layout();

      final mainPainter = TextPainter(
        text: TextSpan(
          text: mainText.toUpperCase(),
          style: TextStyle(
            color: const Color(0xFF1E1E1E),
            fontSize: (mainText.length > 15 ? 12.0 : 16.0) * scaleFactor,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.5 * scaleFactor,
          ),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      );
      mainPainter.layout(maxWidth: 220.0 * scaleFactor);

      final footerPainter = TextPainter(
        text: TextSpan(
          text: footer.toUpperCase(),
          style: TextStyle(
            color: Colors.white,
            fontSize: 8.0 * scaleFactor,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.0 * scaleFactor,
          ),
        ),
        textDirection: TextDirection.ltr,
      );
      footerPainter.layout();

      final double headerW = headerPainter.width + (16.0 * scaleFactor);
      final double headerH = headerPainter.height + (6.0 * scaleFactor);

      final double footerW = footerPainter.width + (16.0 * scaleFactor);
      final double footerH = footerPainter.height + (4.0 * scaleFactor);

      final double contentWidth = [headerW, mainPainter.width, footerW].reduce((a, b) => a > b ? a : b);
      final double innerBoxWidth = contentWidth + (paddingInnerX * 2);

      final double innerBoxHeight = paddingInnerY * 2 + headerH + (6.0 * scaleFactor) + mainPainter.height + (6.0 * scaleFactor) + footerH;

      final double boxWidth = innerBoxWidth + (paddingOuter * 2);
      final double boxHeight = innerBoxHeight + (paddingOuter * 2);

      final double centerX = posX + (boxWidth / 2);
      final double centerY = posY + (boxHeight / 2);

      canvas.save();
      canvas.translate(centerX, centerY);
      if (rotation != 0.0) {
        canvas.rotate(rotation);
      }
      if (scale != 1.0) {
        canvas.scale(scale);
      }
      canvas.translate(-boxWidth / 2, -boxHeight / 2);

      final whitePaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.fill;
      final RRect outerRRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, boxWidth, boxHeight),
        Radius.circular(borderRadiusOuter),
      );
      canvas.drawRRect(outerRRect, whitePaint);

      final shadowPaint = Paint()
        ..color = Colors.black.withOpacity(0.2)
        ..style = PaintingStyle.fill;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 4.0 * scaleFactor, boxWidth, boxHeight),
          Radius.circular(borderRadiusOuter),
        ),
        shadowPaint,
      );
      canvas.drawRRect(outerRRect, whitePaint);

      final yellowPaint = Paint()
        ..color = const Color(0xFFFFC72C)
        ..style = PaintingStyle.fill;
      final borderPaint = Paint()
        ..color = const Color(0xFFDAA520)
        ..strokeWidth = 1.5 * scaleFactor
        ..style = PaintingStyle.stroke;

      final RRect innerRRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(paddingOuter, paddingOuter, innerBoxWidth, innerBoxHeight),
        Radius.circular(borderRadiusInner),
      );
      canvas.drawRRect(innerRRect, yellowPaint);
      canvas.drawRRect(innerRRect, borderPaint);

      final double headerLeft = paddingOuter + (innerBoxWidth - headerW) / 2;
      final double headerTop = paddingOuter + paddingInnerY;

      final redPaint = Paint()
        ..color = const Color(0xFFD12920)
        ..style = PaintingStyle.fill;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(headerLeft, headerTop, headerW, headerH),
          Radius.circular(4.0 * scaleFactor),
        ),
        redPaint,
      );
      headerPainter.paint(
        canvas,
        Offset(headerLeft + (8.0 * scaleFactor), headerTop + (3.0 * scaleFactor)),
      );

      final double mainLeft = paddingOuter + (innerBoxWidth - mainPainter.width) / 2;
      final double mainTop = headerTop + headerH + (6.0 * scaleFactor);

      final shadowPainter = TextPainter(
        text: TextSpan(
          text: mainText.toUpperCase(),
          style: TextStyle(
            color: Colors.white70,
            fontSize: (mainText.length > 15 ? 12.0 : 16.0) * scaleFactor,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.5 * scaleFactor,
          ),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      );
      shadowPainter.layout(maxWidth: 220.0 * scaleFactor);
      shadowPainter.paint(canvas, Offset(mainLeft + 1.0 * scaleFactor, mainTop + 1.0 * scaleFactor));
      mainPainter.paint(canvas, Offset(mainLeft, mainTop));

      final double footerLeft = paddingOuter + (innerBoxWidth - footerW) / 2;
      final double footerTop = mainTop + mainPainter.height + (6.0 * scaleFactor);

      final maroonPaint = Paint()
        ..color = const Color(0xFF6B1D0E)
        ..style = PaintingStyle.fill;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(footerLeft, footerTop, footerW, footerH),
          Radius.circular(4.0 * scaleFactor),
        ),
        maroonPaint,
      );
      footerPainter.paint(
        canvas,
        Offset(footerLeft + (8.0 * scaleFactor), footerTop + (2.0 * scaleFactor)),
      );

      canvas.restore();
    }

    final picture = recorder.endRecording();
    final img = await picture.toImage(videoWidth.round(), videoHeight.round());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    final buffer = byteData!.buffer.asUint8List();

    final tempDir = await getTemporaryDirectory();
    final file = File('${tempDir.path}/emoji_$index.png');
    await file.writeAsBytes(buffer);
    print('Sticker PNG generated programmatically: ${file.path}, size: ${file.lengthSync()} bytes');
    return file;
  }

  Future<File?> _captureTextClipToPng(TextClip clip, double videoWidth, double videoHeight) async {
    try {
      final key = _clipKeys['capture_${clip.id}'];
      if (key == null) {
        print('Error: Capture key for text clip ${clip.id} is null');
        return null;
      }
      final boundary = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) {
        print('Error: RepaintBoundary context is null for text clip ${clip.id}');
        return null;
      }
      
      final double pixelRatio = videoWidth / boundary.size.width;
      final img = await boundary.toImage(pixelRatio: pixelRatio);
      final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return null;
      final bytes = byteData.buffer.asUint8List();
      
      final tempDir = await getTemporaryDirectory();
      final file = File('${tempDir.path}/text_clip_${clip.id}.png');
      await file.writeAsBytes(bytes);
      print('Text clip ${clip.id} captured successfully: ${file.path}, size: ${file.lengthSync()} bytes');
      return file;
    } catch (e) {
      print('Error capturing text clip ${clip.id}: $e');
      return null;
    }
  }

  Future<void> _saveToDraft() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/drafts.json');
      
      List<dynamic> drafts = [];
      if (file.existsSync()) {
        final content = file.readAsStringSync();
        if (content.isNotEmpty) {
          try {
            drafts = json.decode(content);
          } catch (_) {
            drafts = [];
          }
        }
      }
      
      final currentDraftId = widget.initialDraft?['id'] ?? 'draft_${DateTime.now().millisecondsSinceEpoch}';

      final draftMap = {
        'id': currentDraftId,
        'isVideo': widget.isVideo,
        'mediaPath': widget.mediaPath,
        'mockUrl': widget.mockUrl,
        'customCoverPath': widget.initialDraft?['customCoverPath'] ?? widget.initialDraft?['coverImagePath'],
        'coverImagePath': widget.initialDraft?['customCoverPath'] ?? widget.initialDraft?['coverImagePath'],
        'caption': widget.initialDraft?['caption'],
        'selectedDeal': widget.initialDraft?['selectedDeal'],
        'isDealEnabled': widget.initialDraft?['isDealEnabled'],
        'selectedLocation': widget.initialDraft?['selectedLocation'],
        'alsoShareToFeed': widget.initialDraft?['alsoShareToFeed'],
        'selectedFilterName': _selectedFilterName,
        'isMuted': _isMuted,
        'videoClips': _videoClips.map((c) => {
          'id': c.id,
          'mediaPath': c.mediaPath,
          'mockUrl': c.mockUrl,
          'sourceDurationMs': c.sourceDuration.inMilliseconds,
          'trimStartMs': c.trimStart.inMilliseconds,
          'trimEndMs': c.trimEnd.inMilliseconds,
          'speed': c.speed,
          'isFitMode': c.isFitMode,
          'volume': c.volume,
          'scale': c.scale != 1.0 ? c.scale : _videoScale,
          'rotation': c.rotation != 0.0 ? c.rotation : _videoRotation,
          'offsetX': c.offset != Offset.zero ? c.offset.dx : _videoOffset.dx,
          'offsetY': c.offset != Offset.zero ? c.offset.dy : _videoOffset.dy,
          'filterName': c.filterName,
          'isVideo': c.isVideo,
          'transitionType': c.transition?.type.index,
          'transitionDuration': c.transition?.durationSec,
        }).toList(),
        'audioClips': _audioClips.map((c) => {
          'id': c.id,
          'audioName': c.audioName,
          'artistName': c.artistName,
          'imageUrl': c.imageUrl,
          'audioUrl': c.audioUrl,
          'localPath': c.localPath,
          'startTimeMs': c.startTime.inMilliseconds,
          'sourceDurationMs': c.sourceDuration.inMilliseconds,
          'trimStartMs': c.trimStart.inMilliseconds,
          'durationMs': c.duration.inMilliseconds,
          'volume': c.volume,
          'isVoiceover': c.isVoiceover,
        }).toList(),
        'textClips': _textClips.map((c) => {
          'id': c.id,
          'text': c.text,
          'startTimeMs': c.startTime.inMilliseconds,
          'durationMs': c.duration.inMilliseconds,
          'colorValue': c.color.value,
          'fontSize': c.fontSize,
          'fontFamily': c.fontFamily,
          'positionX': c.position.dx,
          'positionY': c.position.dy,
          'alignmentIndex': c.alignment.index,
          'hasBackground': c.hasBackground,
          'effect': c.effect,
          'animation': c.animation,
          'rotation': c.rotation,
          'scale': c.scale,
          'styledRanges': c.styledRanges.map((r) => {
            'start': r.start,
            'end': r.end,
            'color': r.color?.value,
            'fontFamily': r.fontFamily,
            'fontSize': r.fontSize,
            'hasBackground': r.hasBackground,
          }).toList(),
        }).toList(),
        'stickers': _selectedStickers,
        'stickerPositions': _stickerPositions.map((p) => {'dx': p.dx, 'dy': p.dy}).toList(),
        'dateCreated': DateTime.now().toIso8601String(),
      };
      
      final existingIdx = drafts.indexWhere((d) => d['id'] == currentDraftId);
      if (existingIdx >= 0) {
        drafts[existingIdx] = draftMap;
      } else {
        drafts.insert(0, draftMap);
      }
      await file.writeAsString(json.encode(drafts));
      debugPrint('Draft saved successfully to drafts.json (id: $currentDraftId)!');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Draft saved successfully!'),
            backgroundColor: Color(0xFF2C2C2E),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error saving draft: $e');
    }
  }

  Future<bool> _handleExit() async {
    final result = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: const BoxDecoration(
          color: Color(0xFF212124),
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + MediaQuery.of(context).padding.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Center Drag Handle
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Title
            const Text(
              'Save draft?',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),

            // Subtitle
            const Text(
              'If you go back now, you will lose this draft.',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 13.5,
              ),
            ),
            const SizedBox(height: 16),

            // Option 1: Start over (Discard)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.pop(context, 'discard'),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: const Text(
                  'Start over',
                  style: TextStyle(
                    color: Color(0xFFED4956),
                    fontSize: 15.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),

            // Option 2: Save draft
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.pop(context, 'save'),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: const Text(
                  'Save draft',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),

            // Option 2.5: Save as template (Admin Only)
            if (_isAdmin)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.pop(context, 'save_template'),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Row(
                    children: const [
                      Icon(Icons.copy_rounded, color: Color(0xFF007AFF), size: 18),
                      SizedBox(width: 10),
                      Text(
                        'Save as template',
                        style: TextStyle(
                          color: Color(0xFF007AFF),
                          fontSize: 15.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Option 3: Keep editing
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.pop(context, 'cancel'),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: const Text(
                  'Keep editing',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (result == 'save_template') {
      await _saveToTemplate();
      if (mounted) Navigator.of(context).pop();
      return true;
    } else if (result == 'save') {
      await _saveToDraft();
      if (mounted) Navigator.of(context).pop();
      return true;
    } else if (result == 'discard') {
      if (mounted) Navigator.of(context).pop();
      return true;
    }
    return false;
  }

  Future<void> _saveToTemplate() async {
    try {
      final TextEditingController titleController = TextEditingController(
        text: 'Template #${DateTime.now().millisecondsSinceEpoch.toString().substring(8)}',
      );
      final TextEditingController descController = TextEditingController(
        text: 'Ready-to-use video template created by Admin',
      );

      final shouldSave = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF212124),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Save as Template', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 17)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Template Title',
                  labelStyle: TextStyle(color: Colors.white70),
                  enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white30)),
                  focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFF007AFF))),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descController,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Description',
                  labelStyle: TextStyle(color: Colors.white70),
                  enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white30)),
                  focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFF007AFF))),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save Template', style: TextStyle(color: Color(0xFF007AFF), fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );

      if (shouldSave != true) return;

      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/templates.json');
      List<dynamic> templates = [];
      if (file.existsSync()) {
        final content = file.readAsStringSync();
        if (content.isNotEmpty) {
          try {
            templates = json.decode(content);
          } catch (_) {
            templates = [];
          }
        }
      }

      final templateId = 'template_${DateTime.now().millisecondsSinceEpoch}';
      String? coverUrl;
      String? coverPath;

      if (_videoClips.isNotEmpty) {
        coverPath = _videoClips.first.mediaPath;
        coverUrl = _videoClips.first.mockUrl;
      }
      coverPath ??= widget.mediaPath;
      coverUrl ??= widget.mockUrl ?? 'https://images.unsplash.com/photo-1504674900247-0877df9cc836?w=400';

      final templateMap = {
        'id': templateId,
        'title': titleController.text.trim().isNotEmpty ? titleController.text.trim() : 'Reel Template',
        'description': descController.text.trim().isNotEmpty ? descController.text.trim() : 'Admin created template',
        'cover': coverUrl,
        'coverPath': coverPath,
        'isVideo': widget.isVideo,
        'mediaPath': widget.mediaPath,
        'mockUrl': widget.mockUrl,
        'selectedFilterName': _selectedFilterName,
        'isMuted': _isMuted,
        'videoClips': _videoClips.map((c) => {
          'id': c.id,
          'mediaPath': c.mediaPath,
          'mockUrl': c.mockUrl,
          'sourceDurationMs': c.sourceDuration.inMilliseconds,
          'trimStartMs': c.trimStart.inMilliseconds,
          'trimEndMs': c.trimEnd.inMilliseconds,
          'speed': c.speed,
          'isFitMode': c.isFitMode,
          'volume': c.volume,
          'scale': c.scale != 1.0 ? c.scale : _videoScale,
          'rotation': c.rotation != 0.0 ? c.rotation : _videoRotation,
          'offsetX': c.offset != Offset.zero ? c.offset.dx : _videoOffset.dx,
          'offsetY': c.offset != Offset.zero ? c.offset.dy : _videoOffset.dy,
          'filterName': c.filterName,
          'isVideo': c.isVideo,
          'transitionType': c.transition?.type.index,
          'transitionDuration': c.transition?.durationSec,
        }).toList(),
        'audioClips': _audioClips.map((c) => {
          'id': c.id,
          'audioName': c.audioName,
          'artistName': c.artistName,
          'imageUrl': c.imageUrl,
          'audioUrl': c.audioUrl,
          'localPath': c.localPath,
          'startTimeMs': c.startTime.inMilliseconds,
          'sourceDurationMs': c.sourceDuration.inMilliseconds,
          'trimStartMs': c.trimStart.inMilliseconds,
          'durationMs': c.duration.inMilliseconds,
          'volume': c.volume,
          'isVoiceover': c.isVoiceover,
        }).toList(),
        'textClips': _textClips.map((c) => {
          'id': c.id,
          'text': c.text,
          'startTimeMs': c.startTime.inMilliseconds,
          'durationMs': c.duration.inMilliseconds,
          'colorValue': c.color.value,
          'fontSize': c.fontSize,
          'fontFamily': c.fontFamily,
          'positionX': c.position.dx,
          'positionY': c.position.dy,
          'alignmentIndex': c.alignment.index,
          'hasBackground': c.hasBackground,
          'effect': c.effect,
          'animation': c.animation,
          'rotation': c.rotation,
          'scale': c.scale,
          'styledRanges': c.styledRanges.map((r) => {
            'start': r.start,
            'end': r.end,
            'color': r.color?.value,
            'fontFamily': r.fontFamily,
            'fontSize': r.fontSize,
            'hasBackground': r.hasBackground,
          }).toList(),
        }).toList(),
        'stickers': _selectedStickers,
        'stickerPositions': _stickerPositions.map((p) => {'dx': p.dx, 'dy': p.dy}).toList(),
        'dateCreated': DateTime.now().toIso8601String(),
      };

      debugPrint('LOGCAT_DEBUG_TEMPLATE: [Admin Action] User tapped Save as Template. Title: "${templateMap['title']}", Description: "${templateMap['description']}", Clips: ${_videoClips.length}, Audio: ${_audioClips.length}');

      // Immediately inform the admin with a non-blocking SnackBar
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Publishing template to cloud in background. Check notifications...'),
            backgroundColor: Color(0xFF007AFF),
            duration: Duration(seconds: 3),
          ),
        );
      }

      // Run template upload & publishing entirely in background without blocking UI
      unawaited(
        TemplateService.instance.publishTemplate(
          templateData: templateMap,
        ).then((success) {
          debugPrint('LOGCAT_DEBUG_TEMPLATE: [Admin Result] Template publish finished! ID: $templateId, Success: $success');
        }).catchError((err) {
          debugPrint('LOGCAT_DEBUG_TEMPLATE: [Admin Result Error] Template publish failed: $err');
        }),
      );
    } catch (e) {
      debugPrint('Error saving template: $e');
    }
  }

  void _finishEditing() async {
    _pausePlayback();

    // Enforce 15-second maximum reel duration limit
    if (_totalDuration.inMilliseconds > 15500) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: const [
              Icon(Icons.info_outline_rounded, color: Colors.white, size: 22),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Only 15s video is allowed to upload. Please trim your video.',
                  style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFFED4956),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          duration: const Duration(seconds: 4),
        ),
      );
      if (!_isTimelineMode) {
        _slideController.forward();
        setState(() => _isTimelineMode = true);
      }
      return;
    }

    // Serialize audio clips
    String? audioTitle;
    String? audioUrl;
    String? audioPath;
    int trimStartMs = 0;
    int trimEndMs = 0;

    final List<Map<String, dynamic>> serializedAudioClips = _audioClips.map((ac) {
      return {
        'id': ac.id,
        'audioName': ac.audioName,
        'artistName': ac.artistName,
        'audioUrl': ac.audioUrl,
        'localPath': ac.localPath,
        'imageUrl': ac.imageUrl,
        'startTimeMs': ac.startTime.inMilliseconds,
        'durationMs': ac.duration.inMilliseconds,
        'trimStartMs': ac.trimStart.inMilliseconds,
        'volume': ac.volume,
        'isVoiceover': ac.isVoiceover,
      };
    }).toList();

    if (_audioClips.isNotEmpty) {
      final firstAudio = _audioClips.first;
      audioTitle = firstAudio.artistName.isNotEmpty
          ? "${firstAudio.audioName} â€¢ ${firstAudio.artistName}"
          : firstAudio.audioName;
      audioUrl = firstAudio.audioUrl;
      audioPath = firstAudio.localPath;
      trimStartMs = firstAudio.trimStart.inMilliseconds;
      trimEndMs = (firstAudio.trimStart + firstAudio.duration).inMilliseconds;
    }

    final double editVideoVolume = _isMuted ? 0.0 : (_videoClips.isNotEmpty ? _videoClips.first.volume : 1.0);
    final double editMusicVolume = _audioClips.isNotEmpty ? _audioClips.first.volume : 1.0;
    final int editImageDurationMs = _totalDuration.inMilliseconds > 0 ? _totalDuration.inMilliseconds : 7000;
    final int editTrimDurationMs = (trimEndMs > trimStartMs) ? (trimEndMs - trimStartMs) : editImageDurationMs;

    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoAudioSync] EDIT");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoAudioSync] videoVolume = $editVideoVolume");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoAudioSync] musicVolume = $editMusicVolume");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VolumeSync] EDIT");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VolumeSync] videoVolume = $editVideoVolume");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [VolumeSync] musicVolume = $editMusicVolume");

    debugPrint('[MusicTrim] SCREEN = EDIT');
    debugPrint('[MusicTrim] songId = ${_audioClips.isNotEmpty ? _audioClips.first.id : (audioTitle ?? "none")}');
    debugPrint('[MusicTrim] trimStartMs = $trimStartMs');
    debugPrint('[MusicTrim] trimEndMs = $trimEndMs');
    debugPrint('[MusicTrim] trimDurationMs = $editTrimDurationMs');
    debugPrint('[MusicTrim] editStartMs = $trimStartMs');

    final bool isActuallyVideo = _videoClips.isNotEmpty
        ? (_videoClips.length > 1 || _videoClips.any((c) => c.isVideo))
        : (widget.mediaPath != null &&
            !widget.mediaPath!.toLowerCase().endsWith('.jpg') &&
            !widget.mediaPath!.toLowerCase().endsWith('.png') &&
            !widget.mediaPath!.toLowerCase().endsWith('.jpeg') &&
            !widget.mediaPath!.toLowerCase().endsWith('.webp'));

    final bool hasSelectedMusicInEdit = _audioClips.isNotEmpty || (audioUrl != null && audioUrl.isNotEmpty) || (audioPath != null && audioPath.isNotEmpty);
    if (!isActuallyVideo && hasSelectedMusicInEdit) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] hasSelectedMusic = true");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] audioUrl = ${audioUrl ?? 'none'}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] audioPath = ${audioPath ?? 'none'}");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] trimStartMs = $trimStartMs");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] trimDurationMs = $editTrimDurationMs");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] musicVolume = $editMusicVolume");
      debugPrint("LOGCAT_DEBUG_UPLOAD: [ImageMusic] imageDurationMs = $editImageDurationMs");
    }

    void navigateToPublish(String finalOutputPath) {
      if (!mounted) return;
      _pausePlayback();
      for (final clip in _audioClips) {
        clip.audioPlayer.stop().catchError((_) {});
        clip.isPlaying = false;
      }
      _catalogPlayer?.stop().catchError((_) {});
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => PublishReelScreen(
            mediaPath: finalOutputPath,
            isVideo: isActuallyVideo,
            isPostMode: false,
            isMuted: _isMuted,
            videoVolume: editVideoVolume,
            musicVolume: editMusicVolume,
            imageDurationMs: editImageDurationMs,
            filterName: _selectedFilterName,
            audioTitle: audioTitle,
            audioUrl: audioUrl,
            audioPath: audioPath,
            draftId: widget.initialDraft?['id'],
            initialCaption: widget.initialDraft?['caption'],
            initialDeal: widget.initialDraft?['selectedDeal'],
            initialLocation: widget.initialDraft?['selectedLocation'],
            initialAlsoShareToFeed: widget.initialDraft?['alsoShareToFeed'],
            videoClips: _videoClips.map((c) => {
              'id': c.id,
              'mediaPath': c.mediaPath,
              'mockUrl': c.mockUrl,
              'sourceDurationMs': c.sourceDuration.inMilliseconds,
              'trimStartMs': c.trimStart.inMilliseconds,
              'trimEndMs': c.trimEnd.inMilliseconds,
              'speed': c.speed,
              'isFitMode': c.isFitMode,
              'volume': c.volume,
              'scale': c.scale != 1.0 ? c.scale : _videoScale,
              'rotation': c.rotation != 0.0 ? c.rotation : _videoRotation,
              'offsetX': c.offset != Offset.zero ? c.offset.dx : _videoOffset.dx,
              'offsetY': c.offset != Offset.zero ? c.offset.dy : _videoOffset.dy,
              'filterName': c.filterName,
              'isVideo': c.isVideo,
              'thumbnailBytes': c.thumbnailBytes,
              'transitionType': c.transition?.type.index,
              'transitionDuration': c.transition?.durationSec,
            }).toList(),
            textClips: _textClips.map((c) {
              final startSec = c.startTime.inMilliseconds / 1000.0;
              final durSec = c.duration.inMilliseconds / 1000.0;
              final endSec = (c.startTime + c.duration).inMilliseconds / 1000.0;
              debugPrint('[TextTrace] PREVIEW_TRANSFER\nid=${c.id}\ntext="${c.text}"\nstartTime=${startSec.toStringAsFixed(2)}s\nduration=${durSec.toStringAsFixed(2)}s\nendTime=${endSec.toStringAsFixed(2)}s');
              return {
                'id': c.id,
                'text': c.text,
                'startTimeMs': c.startTime.inMilliseconds,
                'durationMs': c.duration.inMilliseconds,
                'color': c.color.value,
                'fontSize': c.fontSize,
                'fontFamily': c.fontFamily,
                'positionDx': c.position.dx,
                'positionDy': c.position.dy,
                'scale': c.scale,
                'rotation': c.rotation,
                'hasBackground': c.hasBackground,
                'alignment': c.alignment.index,
                'effect': c.effect,
                'animation': c.animation,
                'styledRanges': c.styledRanges.map((r) => {
                  'start': r.start,
                  'end': r.end,
                  'color': r.color?.value,
                  'fontFamily': r.fontFamily,
                  'fontSize': r.fontSize,
                  'hasBackground': r.hasBackground,
                }).toList(),
              };
            }).toList(),
            stickers: _selectedStickers,
            stickerPositions: _stickerPositions.map((o) => {'dx': o.dx, 'dy': o.dy}).toList(),
            stickerScales: List<double>.from(_stickerScales),
            stickerRotations: List<double>.from(_stickerRotations),
            audioClips: serializedAudioClips.isNotEmpty ? serializedAudioClips : null,
            trimStartMs: trimStartMs,
            trimEndMs: trimEndMs,
            thumbnailBytes: _videoClips.isNotEmpty ? _videoClips.first.thumbnailBytes : null,
            coverPath: widget.initialDraft?['customCoverPath'] ??
                widget.initialDraft?['coverImagePath'] ??
                ((_videoClips.isNotEmpty && !_videoClips.first.isVideo) ? _videoClips.first.mediaPath : null),
          ),
        ),
      ).then((_) {
        if (mounted) {
          _pausePlayback();
        }
      });
    }

    // Ensure background rendering has the latest editor state
    _notifyRenderManager(immediate: true);

    final String originalSourcePath = _videoClips.isNotEmpty ? (_videoClips.first.mediaPath ?? widget.mediaPath ?? '') : (widget.mediaPath ?? '');
    final bool sourceExists = originalSourcePath.isNotEmpty && File(originalSourcePath).existsSync();
    final bool hasSelectedMusic = hasSelectedMusicInEdit;

    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicTrace] EDIT_TO_PREVIEW");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoPath = $originalSourcePath");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoExists = $sourceExists");
    debugPrint("LOGCAT_DEBUG_UPLOAD: hasSelectedMusic = $hasSelectedMusic");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioUrl = $audioUrl");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioPath = $audioPath");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioClips = $serializedAudioClips");
    debugPrint("LOGCAT_DEBUG_UPLOAD: trimStartMs = $trimStartMs");
    debugPrint("LOGCAT_DEBUG_UPLOAD: trimDurationMs = $editTrimDurationMs");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoVolume = $editVideoVolume");
    debugPrint("LOGCAT_DEBUG_UPLOAD: musicVolume = $editMusicVolume");

    debugPrint("LOGCAT_DEBUG_UPLOAD: [VideoMusicTrace]");
    debugPrint("LOGCAT_DEBUG_UPLOAD: STAGE = EDIT_TO_PREVIEW");
    debugPrint("LOGCAT_DEBUG_UPLOAD: postId = none");
    debugPrint("LOGCAT_DEBUG_UPLOAD: isVideo = $isActuallyVideo");
    debugPrint("LOGCAT_DEBUG_UPLOAD: hasSelectedMusic = $hasSelectedMusic");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoPath = $originalSourcePath");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoExists = $sourceExists");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoUrl = none");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioUrl = $audioUrl");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioPath = $audioPath");
    debugPrint("LOGCAT_DEBUG_UPLOAD: audioExists = ${(audioPath != null && File(audioPath).existsSync()) || (audioUrl != null && audioUrl.isNotEmpty)}");
    debugPrint("LOGCAT_DEBUG_UPLOAD: trimStartMs = $trimStartMs");
    debugPrint("LOGCAT_DEBUG_UPLOAD: trimDurationMs = $editTrimDurationMs");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoVolume = $editVideoVolume");
    debugPrint("LOGCAT_DEBUG_UPLOAD: musicVolume = $editMusicVolume");
    debugPrint("LOGCAT_DEBUG_UPLOAD: isFinalComposited = false");

    debugPrint("LOGCAT_DEBUG_UPLOAD: [PendingVideoAudio] EDIT_TO_PREVIEW");
    debugPrint("LOGCAT_DEBUG_UPLOAD: videoPath = $originalSourcePath");
    debugPrint("LOGCAT_DEBUG_UPLOAD: exists = $sourceExists");
    debugPrint('LOGCAT_DEBUG_FOR_EDIT: [Next] ðŸš€ Instant Next: Opening Publish screen immediately with originalSourcePath: $originalSourcePath');

    // Open PublishReelScreen IMMEDIATELY (0ms delay, no dialogs)
    navigateToPublish(originalSourcePath);
  }

  void _showLogDialog(BuildContext context, String logText) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: const Text('Export Diagnostic Log', style: TextStyle(color: Colors.white, fontSize: 16)),
        content: SizedBox(
          width: double.maxFinite,
          height: 350,
          child: SingleChildScrollView(
            child: SelectableText(
              logText,
              style: const TextStyle(color: Colors.white70, fontFamily: 'monospace', fontSize: 11),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: logText));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Log copied to clipboard!')),
              );
            },
            child: const Text('Copy Log', style: TextStyle(color: Colors.blue)),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _renderVideoWithFFmpeg({String? targetOutputPath}) async {
    final StringBuffer renderLog = StringBuffer();
    renderLog.writeln('=== REEL EXPORT DIAGNOSTIC LOG ===');
    renderLog.writeln('Timestamp: ${DateTime.now().toIso8601String()}');
    renderLog.writeln('IsMuted: $_isMuted');
    renderLog.writeln('Video Clips Count: ${_videoClips.length}');
    renderLog.writeln('Text Clips Count: ${_textClips.length}');
    renderLog.writeln('Stickers Count: ${_selectedStickers.length}');
    renderLog.writeln('Audio Clips Count: ${_audioClips.length}');
    renderLog.writeln('-----------------------------------');

    for (int i = 0; i < _textClips.length; i++) {
      final c = _textClips[i];
      renderLog.writeln('TextClip #$i [ID: ${c.id}]:');
      renderLog.writeln('  Text: "${c.text}"');
      renderLog.writeln('  Start: ${c.startTime.inMilliseconds}ms, Duration: ${c.duration.inMilliseconds}ms');
      renderLog.writeln('  Position: dx=${c.position.dx}, dy=${c.position.dy}');
      renderLog.writeln('  Rotation: ${c.rotation}, Scale: ${c.scale}');
      renderLog.writeln('  Color: ${c.color}, HasBg: ${c.hasBackground}, Font: ${c.fontFamily}');
    }
    renderLog.writeln('-----------------------------------');

    debugPrint('LOGCAT_DEBUG: ========================================');
    debugPrint('LOGCAT_DEBUG: --- EDIT REEL RENDER PIPELINE START ---');
    debugPrint('LOGCAT_DEBUG: ========================================');
    debugPrint('LOGCAT_DEBUG: Global Mute Voice State: $_isMuted');
    debugPrint('LOGCAT_DEBUG: Total Video Clips to Process: ${_videoClips.length}');
    for (int i = 0; i < _videoClips.length; i++) {
      final clip = _videoClips[i];
      debugPrint('LOGCAT_DEBUG:   -> Video Clip #$i [ID: ${clip.id}]:');
      debugPrint('LOGCAT_DEBUG:      - Media Path: ${clip.mediaPath ?? widget.mediaPath}');
      debugPrint('LOGCAT_DEBUG:      - Trim Start: ${clip.trimStart}');
      debugPrint('LOGCAT_DEBUG:      - Timeline Duration: ${clip.timelineDuration}');
      debugPrint('LOGCAT_DEBUG:      - Speed Multiplier: ${clip.speed}x');
      debugPrint('LOGCAT_DEBUG:      - Original Volume: ${clip.volume}');
      debugPrint('LOGCAT_DEBUG:      - Applied Filter: ${clip.filterName}');
    }
    print('Total Background Audio Clips: ${_audioClips.length}');
    for (int i = 0; i < _audioClips.length; i++) {
      final clip = _audioClips[i];
      print('  -> Audio Clip #$i [ID: ${clip.id}]:');
      print('     - Source Path/URL: ${clip.localPath ?? clip.audioUrl}');
      print('     - Trim Start: ${clip.trimStart}');
      print('     - Duration: ${clip.duration}');
      print('     - Volume Level: ${clip.volume}');
    }
    print('Total On-screen Text overlays: ${_textClips.length}');
    for (int i = 0; i < _textClips.length; i++) {
      final clip = _textClips[i];
      print('  -> Text Overlay #$i [ID: ${clip.id}]:');
      print('     - Content: "${clip.text}"');
      print('     - Position: X=${clip.position.dx.toStringAsFixed(2)}, Y=${clip.position.dy.toStringAsFixed(2)}');
      print('     - Font Family: ${clip.fontFamily}');
      print('     - Color: ${clip.color}');
      print('     - Animation Effect: ${clip.animation}');
    }
    print('----------------------------------------');

    setState(() {
      _isExportingVideo = false;
      _exportProgress = 0.0;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Making video in background...'),
        backgroundColor: Color(0xFF007AFF),
        duration: Duration(seconds: 2),
      ),
    );

    try {
      final baseTemp = Directory.systemTemp;
      final privateDir = Directory('${baseTemp.path}/.balt_private_reels');
      if (!privateDir.existsSync()) {
        privateDir.createSync(recursive: true);
        File('${privateDir.path}/.nomedia').createSync();
      }
      final tempDir = privateDir;
      final List<String> processedClipPaths = [];
      final List<double> processedClipDurations = [];

      // 1. Process each video clip (trim, speed, volume, filters)
      for (int i = 0; i < _videoClips.length; i++) {
        final clip = _videoClips[i];
        String inputPath = clip.mediaPath ?? widget.mediaPath ?? '';
        if (inputPath.isEmpty) continue;

        if (inputPath.startsWith('http://') || inputPath.startsWith('https://')) {
          final cached = await _getOrCreateCachedVideo(inputPath);
          if (cached != null) {
            inputPath = cached;
            clip.mediaPath = cached;
          }
        }

        final outputPath = '${tempDir.path}/processed_clip_$i.mp4';
        final outputFile = File(outputPath);
        if (outputFile.existsSync()) {
          outputFile.deleteSync();
        }

        final double startSec = clip.trimStart.inMilliseconds / 1000.0;
        double durationSec = (clip.timelineDuration.inMilliseconds / 1000.0) / (clip.speed > 0 ? clip.speed : 1.0);
        if (!clip.isVideo && _audioClips.isNotEmpty && _videoClips.length == 1) {
          final maxAudioEnd = _audioClips.map((a) => (a.startTime + a.duration).inMilliseconds / 1000.0).fold<double>(0.0, (prev, elem) => elem > prev ? elem : prev);
          if (maxAudioEnd > 0) {
            durationSec = maxAudioEnd.clamp(5.0, 30.0);
          }
        }

        // Speed multiplier
        final double ptsMultiplier = 1.0 / clip.speed;
        final double atempo = clip.speed;

        final bool isImageClip = !clip.isVideo ||
            inputPath.toLowerCase().endsWith('.jpg') ||
            inputPath.toLowerCase().endsWith('.jpeg') ||
            inputPath.toLowerCase().endsWith('.png') ||
            inputPath.toLowerCase().endsWith('.webp');

        final double clipRot = clip.rotation != 0.0 ? clip.rotation : (i == 0 ? _videoRotation : 0.0);
        final double clipSc = clip.scale != 1.0 ? clip.scale : (i == 0 ? _videoScale : 1.0);
        final Offset clipOff = clip.offset != Offset.zero ? clip.offset : (i == 0 ? _videoOffset : Offset.zero);
        final double exportDx = clipOff.dx * 2.0;
        final double exportDy = clipOff.dy * 2.0;

        // Build simple, robust video filter with fixed fps & timebase so xfade concat transitions work perfectly
        String videoFilter = '';
        if (!isImageClip) {
          videoFilter = 'setpts=${ptsMultiplier}*PTS,';
        }

        if (clipRot.abs() > 0.001 || (clipSc - 1.0).abs() > 0.01 || clipOff != Offset.zero) {
          videoFilter += 'scale=720:1280:force_original_aspect_ratio=decrease';
          if ((clipSc - 1.0).abs() > 0.01) {
            videoFilter += ',scale=w=trunc(iw*${clipSc.toStringAsFixed(3)}/2)*2:h=trunc(ih*${clipSc.toStringAsFixed(3)}/2)*2';
          }
          if (clipRot.abs() > 0.001) {
            videoFilter += ',rotate=${clipRot.toStringAsFixed(4)}:ow=\'rotw(${clipRot.toStringAsFixed(4)})\':oh=\'roth(${clipRot.toStringAsFixed(4)})\':fillcolor=black';
          }
          videoFilter += ',pad=max(720\\,iw):max(1280\\,ih):(ow-iw)/2:(oh-ih)/2:color=black';
          videoFilter += ',crop=720:1280:\'min(max(0\\,(in_w-720)/2-${exportDx.round()})\\,in_w-720)\':\'min(max(0\\,(in_h-1280)/2-${exportDy.round()})\\,in_h-1280)\',fps=30,settb=AVTB,format=yuv420p';
        } else {
          videoFilter += 'scale=720:1280:force_original_aspect_ratio=decrease,pad=720:1280:(720-iw)/2:(1280-ih)/2:color=black,fps=30,settb=AVTB,format=yuv420p';
        }

        // Apply color filter if set
        if (clip.filterName != null && clip.filterName != 'Normal' && clip.filterName != 'No effect') {
          final n = clip.filterName!.toLowerCase();
          if (n.contains('grayscale') || n.contains('gray') || n.contains('black') || n.contains('mono') || n.contains('bw')) {
            videoFilter += ',hue=s=0';
          } else if (n.contains('sepia')) {
            videoFilter += ',colorchannelmixer=.393:.769:.189:0:.349:.686:.168:0:.272:.534:.131';
          } else if (n.contains('warm') || n.contains('dazzling') || n.contains('gold')) {
            videoFilter += ',eq=saturation=1.3:gamma_r=1.1';
          } else if (n.contains('cool') || n.contains('aqua')) {
            videoFilter += ',eq=saturation=1.2:gamma_b=1.2';
          } else if (n.contains('vintage')) {
            videoFilter += ',eq=saturation=0.8:contrast=1.1';
          }
        }

        final double clipVol = _isMuted ? 0.0 : clip.volume;
        String audioFilter = 'volume=$clipVol';
        if (atempo != 1.0) {
          if (atempo >= 0.5 && atempo <= 2.0) {
            audioFilter += ',atempo=$atempo';
          } else if (atempo < 0.5) {
            audioFilter += ',atempo=0.5';
          } else {
            audioFilter += ',atempo=2.0';
          }
        }

        renderLog.writeln('Step 1 Clip #$i: isImage=$isImageClip, inputPath=$inputPath, duration=$durationSec');
        // Log input file info
        final inputFile = File(inputPath);
        if (inputFile.existsSync()) {
          renderLog.writeln('  Input file exists, size: ${inputFile.lengthSync()} bytes');
          debugPrint('LOGCAT_DEBUG: [Clip#$i] Input: $inputPath (${inputFile.lengthSync()} bytes, isImage=$isImageClip)');
        } else {
          renderLog.writeln('  WARNING: Input file does NOT exist!');
          debugPrint('LOGCAT_DEBUG: [Clip#$i] WARNING: Input file MISSING: $inputPath');
        }
        debugPrint('LOGCAT_DEBUG: [Clip#$i] videoFilter: $videoFilter');
        debugPrint('LOGCAT_DEBUG: [Clip#$i] audioFilter: $audioFilter');

        final String cmd;
        if (isImageClip) {
          // Simple image-to-video: 30fps, scale to 720x1280, generate silent audio with explicit mapping
          cmd = '-loop 1 -framerate 30 -t $durationSec -i "$inputPath" -f lavfi -t $durationSec -i anullsrc=r=44100:cl=stereo -map 0:v -map 1:a -vf "$videoFilter" -c:v libx264 -c:a aac -ar 44100 -ac 2 -pix_fmt yuv420p -shortest -preset superfast -y "$outputPath"';
        } else {
          // Simple video processing: 30fps, scale to 720x1280, keep or process audio
          cmd = '-ss $startSec -t $durationSec -i "$inputPath" -vf "$videoFilter" -af "$audioFilter" -c:v libx264 -c:a aac -ar 44100 -ac 2 -pix_fmt yuv420p -preset superfast -y "$outputPath"';
        }

        renderLog.writeln('Step 1 Clip #$i Primary Command: $cmd');
        debugPrint('LOGCAT_DEBUG: Executing FFmpeg command for Clip #$i (IsImage: $isImageClip):');
        debugPrint('LOGCAT_DEBUG:   Command: $cmd');
        final session = await FFmpegKit.execute(cmd);
        final returnCode = await session.getReturnCode();
        final logs = await session.getOutput();
        renderLog.writeln('Step 1 Clip #$i Primary Return Code: $returnCode');
        debugPrint('LOGCAT_DEBUG:   Return Code: $returnCode | Logs: $logs');
 
        if (ReturnCode.isSuccess(returnCode)) {
          final outFile = File(outputPath);
          final outSize = outFile.existsSync() ? outFile.lengthSync() : 0;
          renderLog.writeln('Step 1 Clip #$i Primary Success: $outputPath ($outSize bytes)');
          debugPrint('LOGCAT_DEBUG:   Clip #$i SUCCESS. Output: $outSize bytes');
          processedClipPaths.add(outputPath);
          processedClipDurations.add(durationSec);
        } else {
          renderLog.writeln('Step 1 Clip #$i Primary Failed. Trying simple fallback...');
          debugPrint('LOGCAT_DEBUG:   Primary failed. Trying simple fallback...');
          // Simplest possible fallback - just scale, provide silent audio so concat doesn't fail
          final String fallbackCmd;
          if (isImageClip) {
            fallbackCmd = '-loop 1 -framerate 30 -t $durationSec -i "$inputPath" -f lavfi -t $durationSec -i anullsrc=r=44100:cl=stereo -map 0:v -map 1:a -vf "scale=720:1280,format=yuv420p" -c:v libx264 -c:a aac -ar 44100 -ac 2 -pix_fmt yuv420p -shortest -preset superfast -y "$outputPath"';
          } else {
            fallbackCmd = '-ss $startSec -t $durationSec -i "$inputPath" -f lavfi -t $durationSec -i anullsrc=r=44100:cl=stereo -map 0:v -map 1:a -vf "scale=720:1280,format=yuv420p" -c:v libx264 -c:a aac -ar 44100 -ac 2 -pix_fmt yuv420p -shortest -preset superfast -y "$outputPath"';
          }
          renderLog.writeln('Step 1 Clip #$i Fallback Command: $fallbackCmd');
          final fallbackSession = await FFmpegKit.execute(fallbackCmd);
          final fallbackCode = await fallbackSession.getReturnCode();
          final fallbackLogs = await fallbackSession.getOutput();
          renderLog.writeln('Step 1 Clip #$i Fallback Return Code: $fallbackCode | Logs: $fallbackLogs');

          if (ReturnCode.isSuccess(fallbackCode)) {
            renderLog.writeln('Step 1 Clip #$i Fallback Success: $outputPath');
            processedClipPaths.add(outputPath);
            processedClipDurations.add(durationSec);
          } else {
            renderLog.writeln('Step 1 Clip #$i FAILED ALL COMMANDS!');
            debugPrint('LOGCAT_DEBUG:   Clip #$i FAILED ALL COMMANDS. Logs: $fallbackLogs');
          }
        }

        if (mounted) {
          setState(() {
            _exportProgress = (i + 1) / (_videoClips.length + 2) * 0.7;
          });
        }
      }

      if (processedClipPaths.isEmpty) {
        throw Exception('Failed to process video clips.');
      }

      // 2. Concatenate video clips with XFADE transitions if applied
      print('Concatenating processed clips...');
      final concatVideoPath = '${tempDir.path}/concat_video.mp4';
      final concatFile = File(concatVideoPath);
      if (concatFile.existsSync()) {
        concatFile.deleteSync();
      }

      if (processedClipPaths.length == 1) {
        print('Only 1 clip processed. Copying directly to concat path.');
        await File(processedClipPaths.first).copy(concatVideoPath);
      } else {
        bool hasTransitions = false;
        for (int i = 1; i < _videoClips.length; i++) {
          if (_videoClips[i].transition != null && _videoClips[i].transition!.type != TransitionType.none) {
            hasTransitions = true;
            break;
          }
        }

        bool xfadeSucceeded = false;
        if (hasTransitions && processedClipPaths.length == _videoClips.length && processedClipDurations.length == _videoClips.length) {
          try {
            String _getFFmpegTransitionName(TransitionType type) {
              switch (type) {
                case TransitionType.warp:
                  return 'squeezeh';
                case TransitionType.spin:
                  return 'radial';
                case TransitionType.zoom:
                case TransitionType.zoomIn:
                  return 'zoomin';
                case TransitionType.zoomOut:
                  return 'zoomin';
                case TransitionType.blur:
                  return 'hblur';
                case TransitionType.fade:
                case TransitionType.crossFade:
                  return 'fade';
                case TransitionType.slide:
                case TransitionType.slideLeft:
                  return 'slideleft';
                case TransitionType.slideRight:
                  return 'slideright';
                case TransitionType.slideUp:
                  return 'slideup';
                case TransitionType.slideDown:
                  return 'slidedown';
                case TransitionType.wipe:
                  return 'wipeleft';
                case TransitionType.glitch:
                  return 'pixelize';
                case TransitionType.dissolve:
                  return 'dissolve';
                case TransitionType.fadeToBlack:
                  return 'fadeblack';
                case TransitionType.fadeToWhite:
                case TransitionType.flash:
                  return 'fadewhite';
                case TransitionType.push:
                  return 'slideleft';
                case TransitionType.circleReveal:
                  return 'circleopen';
                case TransitionType.none:
                default:
                  return 'fade';
              }
            }

            String inputArgs = '';
            for (int i = 0; i < processedClipPaths.length; i++) {
              inputArgs += ' -i "${processedClipPaths[i]}"';
            }

            String filterComplex = '';
            String lastV = '[0:v]';
            String lastA = '[0:a]';
            double currentCumDur = processedClipDurations[0];

            for (int i = 1; i < processedClipPaths.length; i++) {
              final clip = _videoClips[i];
              final trans = clip.transition;
              final bool isTrans = trans != null && trans.type != TransitionType.none;
              final double transDur = isTrans
                  ? trans.durationSec.clamp(0.1, (processedClipDurations[i - 1] * 0.5).clamp(0.1, 2.0))
                  : 0.001;
              final String transName = isTrans ? _getFFmpegTransitionName(trans.type) : 'fade';

              double offset = currentCumDur - transDur;
              if (offset < 0) offset = 0;

              final String nextV = (i == processedClipPaths.length - 1) ? '[v_concat]' : '[v$i]';
              final String nextA = (i == processedClipPaths.length - 1) ? '[a_concat]' : '[a$i]';

              filterComplex += '$lastV[$i:v]xfade=transition=$transName:duration=${transDur.toStringAsFixed(3)}:offset=${offset.toStringAsFixed(3)},format=yuv420p$nextV;';
              filterComplex += '$lastA[$i:a]acrossfade=d=${transDur.toStringAsFixed(3)}$nextA;';

              lastV = nextV;
              lastA = nextA;
              currentCumDur = offset + processedClipDurations[i];
            }
            // Remove trailing semicolon - FFmpeg filter_complex must NOT end with ;
            if (filterComplex.endsWith(';')) {
              filterComplex = filterComplex.substring(0, filterComplex.length - 1);
            }

            final xfadeCmd = '$inputArgs -filter_complex "$filterComplex" -map "[v_concat]" -map "[a_concat]" -c:v libx264 -pix_fmt yuv420p -preset superfast -y "$concatVideoPath"';
            renderLog.writeln('XFADE Concat Command: $xfadeCmd');
            debugPrint('LOGCAT_DEBUG: Executing XFADE Concat Command:\n$xfadeCmd');

            final xfadeSession = await FFmpegKit.execute(xfadeCmd);
            final xfadeReturnCode = await xfadeSession.getReturnCode();
            final xfadeLogs = await xfadeSession.getOutput();
            renderLog.writeln('XFADE Concat Return Code: $xfadeReturnCode');
            debugPrint('LOGCAT_DEBUG: XFADE Concat Return Code: $xfadeReturnCode | Logs: $xfadeLogs');

            if (ReturnCode.isSuccess(xfadeReturnCode)) {
              xfadeSucceeded = true;
              renderLog.writeln('XFADE Concat Successful!');
              debugPrint('LOGCAT_DEBUG: XFADE Concat Successful!');
            } else {
              renderLog.writeln('Primary audio+video XFADE failed ($xfadeReturnCode). Trying Video-Only XFADE...');
              debugPrint('LOGCAT_DEBUG: Primary audio+video XFADE failed ($xfadeReturnCode). Trying Video-Only XFADE...');
              try {
                String vidFilter = '';
                String lastVid = '[0:v]';
                double cumDur = processedClipDurations[0];
                for (int i = 1; i < processedClipPaths.length; i++) {
                  final clip = _videoClips[i];
                  final trans = clip.transition;
                  final bool isTrans = trans != null && trans.type != TransitionType.none;
                  final double transDur = isTrans
                      ? trans.durationSec.clamp(0.1, (processedClipDurations[i - 1] * 0.5).clamp(0.1, 2.0))
                      : 0.001;
                  final String transName = isTrans ? _getFFmpegTransitionName(trans.type) : 'fade';
                  double offset = cumDur - transDur;
                  if (offset < 0) offset = 0;
                  final String nextVid = (i == processedClipPaths.length - 1) ? '[v_concat]' : '[v$i]';
                  vidFilter += '$lastVid[$i:v]xfade=transition=$transName:duration=${transDur.toStringAsFixed(3)}:offset=${offset.toStringAsFixed(3)},format=yuv420p$nextVid;';
                  lastVid = nextVid;
                  cumDur = offset + processedClipDurations[i];
                }
                vidFilter += 'anullsrc=r=44100:cl=stereo[a_concat]';
                final vidXfadeCmd = '$inputArgs -filter_complex "$vidFilter" -map "[v_concat]" -map "[a_concat]" -c:v libx264 -c:a aac -b:a 128k -ar 44100 -ac 2 -pix_fmt yuv420p -preset superfast -shortest -y "$concatVideoPath"';
                final vidSession = await FFmpegKit.execute(vidXfadeCmd);
                final vidCode = await vidSession.getReturnCode();
                if (ReturnCode.isSuccess(vidCode) && File(concatVideoPath).existsSync() && File(concatVideoPath).lengthSync() > 1000) {
                  xfadeSucceeded = true;
                  renderLog.writeln('Video-Only XFADE Concat Successful!');
                  debugPrint('LOGCAT_DEBUG: Video-Only XFADE Concat Successful!');
                }
              } catch (e2) {
                renderLog.writeln('Video-Only XFADE exception: $e2');
              }
            }
          } catch (e) {
            renderLog.writeln('XFADE exception: $e');
            debugPrint('LOGCAT_DEBUG: XFADE exception: $e');
          }
        }

        if (!xfadeSucceeded) {
          print('Running robust transcoding concatenation...');
          String inputs = '';
          String maps = '';
          for (int i = 0; i < processedClipPaths.length; i++) {
            inputs += ' -i "${processedClipPaths[i]}"';
            maps += '[$i:v][$i:a]';
          }
          final fallbackConcatCmd = '$inputs -filter_complex "${maps}concat=n=${processedClipPaths.length}:v=1:a=1[v][a]" -map "[v]" -map "[a]" -c:v libx264 -pix_fmt yuv420p -preset superfast -y "$concatVideoPath"';
          print('  Fallback Concat Command: $fallbackConcatCmd');
          final fallbackConcatSession = await FFmpegKit.execute(fallbackConcatCmd);
          final fallbackConcatCode = await fallbackConcatSession.getReturnCode();
          print('  Fallback Concat Return Code: $fallbackConcatCode');
          
          if (!ReturnCode.isSuccess(fallbackConcatCode)) {
            final listFile = File('${tempDir.path}/clips_list.txt');
            final contents = processedClipPaths.map((p) => "file '$p'").join('\n');
            await listFile.writeAsString(contents);
            final copyConcatCmd = '-f concat -safe 0 -i "${listFile.path}" -c copy -y "$concatVideoPath"';
            await FFmpegKit.execute(copyConcatCmd);
          }
        }
      }

      // 2.5. Burn Text Overlays & Emojis/Stickers via Native Drawtext with file-based inputs
      String _getSystemFont() {
        final paths = [
          '/system/fonts/Roboto-Regular.ttf',
          '/system/fonts/NotoSans-Regular.ttf',
          '/system/fonts/DroidSans.ttf',
        ];
        for (final path in paths) {
          if (File(path).existsSync()) return path;
        }
        // Fallback: Dynamically search /system/fonts/ for ANY ttf/ttc file
        try {
          final dir = Directory('/system/fonts');
          if (dir.existsSync()) {
            final files = dir.listSync();
            for (final file in files) {
              if (file.path.endsWith('.ttf') || file.path.endsWith('.ttc')) {
                return file.path;
              }
            }
          }
        } catch (e) {
          print('Error listing system fonts: $e');
        }
        return '';
      }

      String _getEmojiFont() {
        final paths = [
          '/system/fonts/NotoColorEmoji.ttf',
          '/system/fonts/NotoColorEmojiLegacy.ttf',
          '/system/fonts/DroidSansFallback.ttf',
        ];
        for (final path in paths) {
          if (File(path).existsSync()) return path;
        }
        return _getSystemFont();
      }

      final String fontPath = _getSystemFont();
      final double videoHeight = 1280.0;

      // STAGE A: Burn Text Clips using canvas-rasterized PNG overlays (preserves wrapping, scale, rotation and background flawlessly)
      if (_textClips.isNotEmpty) {
        String overlayInputs = '';
        String filterGraph = '';
        String currentStream = '[0:v]';

        for (int idx = 0; idx < _textClips.length; idx++) {
          final clip = _textClips[idx];
          final startSec = clip.startTime.inMilliseconds / 1000.0;
          final endSec = (clip.startTime + clip.duration).inMilliseconds / 1000.0;
          
          try {
            final file = await _rasterizeTextClipToPng(clip, 720.0, 1280.0);
            final exists = file.existsSync();
            final bytes = exists ? file.lengthSync() : 0;
            renderLog.writeln('STAGE A Rasterize TextClip #$idx: path=${file.path}, exists=$exists, bytes=$bytes');

            overlayInputs += ' -i "${file.path}"';
            final inputIdx = idx + 1;
            final nextStream = '[v$inputIdx]';

            if (filterGraph.isNotEmpty) {
              filterGraph += '; ';
            }

            final anim = clip.animation;
            String streamToOverlay = '[$inputIdx:v]';

            if (anim == 'Typewriter') {
              final prepStream = '[tw$inputIdx]';
              filterGraph += '[$inputIdx:v]crop=w=\'min(iw, max(1, iw*(t-$startSec)/1.5))\':h=ih$prepStream; ';
              streamToOverlay = prepStream;
            } else if (anim == 'Step By Step') {
              final prepStream = '[step$inputIdx]';
              filterGraph += '[$inputIdx:v]crop=w=\'min(iw, max(1, iw*(t-$startSec)/2.5))\':h=ih$prepStream; ';
              streamToOverlay = prepStream;
            } else if (anim == 'Fade') {
              final prepStream = '[fade$inputIdx]';
              filterGraph += '[$inputIdx:v]format=rgba,colorchannelmixer=aa=\'min(1, (t-$startSec)*2.0)\'$prepStream; ';
              streamToOverlay = prepStream;
            }

            String overlayPos = 'x=0:y=0';
            if (anim == 'Jump') {
              overlayPos = "x=0:y='-abs(sin((t-$startSec)*6.0))*35'";
            } else if (anim == 'Slide') {
              overlayPos = "x='min(0, -250 + (t-$startSec)*750)':y=0";
            } else if (anim == 'Pop') {
              overlayPos = "x='sin((t-$startSec)*10.0)*12':y='cos((t-$startSec)*10.0)*12'";
            } else if (anim == 'Zoom') {
              overlayPos = "x='-abs(sin((t-$startSec)*3.0))*25':y='-abs(sin((t-$startSec)*3.0))*25'";
            }

            filterGraph += '${currentStream}${streamToOverlay}overlay=$overlayPos:eof_action=repeat:enable=\'between(t,$startSec,$endSec)\'$nextStream';
            currentStream = nextStream;
          } catch (e, s) {
            renderLog.writeln('STAGE A ERROR rasterizing TextClip #$idx: $e\n$s');
            print('Error rasterizing text clip #$idx: $e');
            print(s);
          }
        }

        if (filterGraph.isNotEmpty) {
          final mapOut = currentStream;
          
          print('Applying canvas text overlays: $filterGraph');
          final textOutPath = '${tempDir.path}/text_video.mp4';
          final textOutFile = File(textOutPath);
          if (textOutFile.existsSync()) {
            textOutFile.deleteSync();
          }

          final textCmd = '-i "$concatVideoPath" $overlayInputs -filter_complex "$filterGraph" -map "$mapOut" -map 0:a? -c:a copy -preset superfast -y "$textOutPath"';
          renderLog.writeln('STAGE A FFmpeg Command: $textCmd');
          print('Executing Text Overlay Command: $textCmd');
          final session = await FFmpegKit.execute(textCmd);
          final code = await session.getReturnCode();
          final logs = await session.getOutput();
          renderLog.writeln('STAGE A Return Code: $code');
          renderLog.writeln('STAGE A FFmpeg Output Logs:\n$logs');
          print('Text Overlay Return Code: $code');
          print('Text Overlay Logs:\n$logs');
          if (ReturnCode.isSuccess(code)) {
            renderLog.writeln('STAGE A Success: text_video.mp4 generated');
            print('Text overlays burned successfully.');
            await File(textOutPath).copy(concatVideoPath);
          } else {
            renderLog.writeln('STAGE A FAILED: Return code is not success ($code)');
            print('ERROR: Failed to burn text overlays.');
          }
        }
      }

      // STAGE B: Burn Emojis/Stickers using rasterized PNGs and FFmpeg overlay filter
      if (_selectedStickers.isNotEmpty) {
        String overlayInputs = '';
        String filterGraph = '';
        String currentStream = '[0:v]';

        for (int idx = 0; idx < _selectedStickers.length; idx++) {
          final emoji = _selectedStickers[idx];
          final pos = _stickerPositions[idx];
          double parentWidth = 360.0;
          double parentHeight = 640.0;
          final RenderBox? renderBox = _previewContainerKey.currentContext?.findRenderObject() as RenderBox?;
          if (renderBox != null) {
            parentWidth = renderBox.size.width;
            parentHeight = renderBox.size.height;
          }
          final scale = idx < _stickerScales.length ? _stickerScales[idx] : 1.0;
          final rotation = idx < _stickerRotations.length ? _stickerRotations[idx] : 0.0;
          
          try {
            final file = await _rasterizeEmojiToPng(
              emoji: emoji,
              videoWidth: 720.0,
              videoHeight: 1280.0,
              parentWidth: parentWidth,
              parentHeight: parentHeight,
              position: pos,
              scale: scale,
              rotation: rotation,
              index: idx,
            );
            overlayInputs += ' -i "${file.path}"';
            final inputIdx = idx + 1;
            final nextStream = '[v$inputIdx]';

            if (filterGraph.isNotEmpty) {
              filterGraph += ';';
            }
            filterGraph += '${currentStream}[$inputIdx:v]overlay=x=0:y=0$nextStream';
            currentStream = nextStream;
          } catch (e, s) {
            print('Error rasterizing emoji #$idx: $e');
            print(s);
          }
        }

        if (filterGraph.isNotEmpty) {
          final mapOut = currentStream;
          
          print('Applying emoji PNG overlays: $filterGraph');
          final emojiOutPath = '${tempDir.path}/emoji_video.mp4';
          final emojiOutFile = File(emojiOutPath);
          if (emojiOutFile.existsSync()) {
            emojiOutFile.deleteSync();
          }

          final emojiCmd = '-i "$concatVideoPath" $overlayInputs -filter_complex "$filterGraph" -map "$mapOut" -map 0:a? -c:a copy -preset superfast -y "$emojiOutPath"';
          print('Executing Emoji Overlay Command: $emojiCmd');
          final session = await FFmpegKit.execute(emojiCmd);
          final code = await session.getReturnCode();
          final logs = await session.getOutput();
          print('Emoji Overlay Return Code: $code');
          print('Emoji Overlay Logs:\n$logs');
          if (ReturnCode.isSuccess(code)) {
            print('Emoji overlays burned successfully.');
            await File(emojiOutPath).copy(concatVideoPath);
          } else {
            print('ERROR: Failed to burn emoji overlays.');
          }
        }
      }

      if (mounted) {
        setState(() {
          _exportProgress = 0.8;
        });
      }

      // 3. Mix background music tracks onto the concat video
      print('Mixing background music...');
      final finalOutputPath = targetOutputPath ?? '${tempDir.path}/final_output_${DateTime.now().millisecondsSinceEpoch}.mp4';
      final finalOutputFile = File(finalOutputPath);
      if (finalOutputFile.existsSync()) {
        finalOutputFile.deleteSync();
      }

      if (_audioClips.isEmpty) {
        print('No background music clips found. Copying concat video to final output.');
        await File(concatVideoPath).copy(finalOutputPath);
      } else {
        // Build inputs and filter graph for mixing multiple audio tracks dynamically
        String inputs = '-i "$concatVideoPath"';
        String filterGraph = '';
        String mixInputs = '';
        int totalMixInputs = 0;

        final bool hasOriginalAudio = !_isMuted && _videoClips.any((c) => c.isVideo && c.volume > 0.0);
        if (hasOriginalAudio) {
          filterGraph = '[0:a]volume=1.0[a0]';
          mixInputs = '[a0]';
          totalMixInputs = 1;
        }

        int validTrackCount = 0;
        for (int i = 0; i < _audioClips.length; i++) {
          final clip = _audioClips[i];
          final path = clip.localPath ?? clip.audioUrl;
          if (path.isEmpty) continue;

          final double trimStartSec = clip.trimStart.inMilliseconds / 1000.0;
          final double durationSec = clip.duration.inMilliseconds / 1000.0;
          final double vol = clip.volume;
          final int delayMs = clip.startTime.inMilliseconds;

          inputs += ' -ss $trimStartSec -t $durationSec -i "$path"';
          
          final int inputIdx = validTrackCount + 1;
          final String delayFilter = delayMs > 0 ? 'adelay=$delayMs|$delayMs,' : '';
          
          if (filterGraph.isNotEmpty) {
            filterGraph += ';';
          }
          filterGraph += '[$inputIdx:a]${delayFilter}volume=$vol[a$inputIdx]';
          mixInputs += '[a$inputIdx]';
          validTrackCount++;
          totalMixInputs++;
        }

        if (validTrackCount > 0) {
          final String finalFilterGraph;
          if (!hasOriginalAudio && validTrackCount == 1) {
            final clip = _audioClips.firstWhere((c) => (c.localPath ?? c.audioUrl).isNotEmpty);
            final double vol = clip.volume;
            final int delayMs = clip.startTime.inMilliseconds;
            final String delayFilter = delayMs > 0 ? 'adelay=$delayMs|$delayMs,' : '';
            finalFilterGraph = '[1:a]${delayFilter}volume=$vol,aformat=sample_fmts=fltp:sample_rates=44100:channel_layouts=stereo[a]';
          } else {
            finalFilterGraph = '$filterGraph;$mixInputs amix=inputs=$totalMixInputs:duration=first[a]';
          }

          final mixCmd = '$inputs -filter_complex "$finalFilterGraph" -map 0:v -map "[a]" -preset superfast -y "$finalOutputPath"';
          
          print('Executing Multi-Audio Mix Command:');
          print('  Command: $mixCmd');
          final mixSession = await FFmpegKit.execute(mixCmd);
          final mixReturnCode = await mixSession.getReturnCode();
          print('  Mix Return Code: $mixReturnCode');
          
          if (!ReturnCode.isSuccess(mixReturnCode)) {
            print('  Mix command failed. Trying fallback multi-audio mixing...');
            String fallbackFilterGraph = '';
            String fallbackMixInputs = '';
            for (int i = 0; i < validTrackCount; i++) {
              final clip = _audioClips[i];
              final double vol = clip.volume;
              final int delayMs = clip.startTime.inMilliseconds;
              final int inputIdx = i + 1;
              final String delayFilter = delayMs > 0 ? 'adelay=$delayMs|$delayMs,' : '';
              
              if (fallbackFilterGraph.isNotEmpty) {
                fallbackFilterGraph += ';';
              }
              fallbackFilterGraph += '[$inputIdx:a]${delayFilter}volume=$vol[a$inputIdx]';
              fallbackMixInputs += '[a$inputIdx]';
            }
            final String finalFallbackFilter = validTrackCount > 1
                ? '$fallbackFilterGraph;$fallbackMixInputs amix=inputs=$validTrackCount:duration=longest[a]'
                : '[1:a]aformat=sample_fmts=fltp:sample_rates=44100:channel_layouts=stereo[a]';
            final fallbackMixCmd = '$inputs -filter_complex "$finalFallbackFilter" -map 0:v -map "[a]" -preset superfast -y "$finalOutputPath"';
            
            print('  Fallback Mix Command: $fallbackMixCmd');
            final fallbackMixSession = await FFmpegKit.execute(fallbackMixCmd);
            final fallbackMixCode = await fallbackMixSession.getReturnCode();
            print('  Fallback Mix Return Code: $fallbackMixCode');
          }
        }

        if (!File(finalOutputPath).existsSync()) {
          print('Mixed file missing, copying concat video to final output as fallback.');
          await File(concatVideoPath).copy(finalOutputPath);
        }
      }

      if (mounted) {
        setState(() {
          _exportProgress = 1.0;
          _isExportingVideo = false;
        });
      }

      // 4. Video is kept only in private temp storage (invisible to Gallery)
      final finalFile = File(finalOutputPath);
      final finalExists = finalFile.existsSync();
      final finalSize = finalExists ? finalFile.lengthSync() : 0;
      debugPrint("LOGCAT_DEBUG: ===== RENDER COMPLETE =====");
      debugPrint("LOGCAT_DEBUG: Final video: $finalOutputPath");
      debugPrint("LOGCAT_DEBUG: Final file exists: $finalExists, size: $finalSize bytes");
      renderLog.writeln('===== RENDER COMPLETE =====');
      renderLog.writeln('Final video: $finalOutputPath');
      renderLog.writeln('Final file exists: $finalExists, size: $finalSize bytes');

      // Write diagnostic logs to multiple locations for easy access
      try {
        final String fullLog = renderLog.toString();
        
        // Save to app documents
        final docDir = await getApplicationDocumentsDirectory();
        final logsFile = File('${docDir.path}/ffmpeg_logs.txt');
        await logsFile.writeAsString(fullLog);
        debugPrint('LOGCAT_DEBUG: Saved logs to: ${logsFile.path}');
        
        // Also save to external storage for easy access
        try {
          final extDir = Directory('/storage/emulated/0/Download');
          if (extDir.existsSync()) {
            final extLogFile = File('${extDir.path}/balt_ffmpeg_logs.txt');
            await extLogFile.writeAsString(fullLog);
            debugPrint('LOGCAT_DEBUG: Saved logs to Download folder: ${extLogFile.path}');
          }
        } catch (e2) {
          debugPrint('LOGCAT_DEBUG: Could not save to Downloads: $e2');
        }
        
        // Print full log to logcat for debugging
        debugPrint('LOGCAT_DEBUG: ===== FULL RENDER LOG START =====');
        final logLines = fullLog.split('\n');
        for (final line in logLines) {
          debugPrint('LOGCAT_DEBUG: LOG> $line');
        }
        debugPrint('LOGCAT_DEBUG: ===== FULL RENDER LOG END =====');
      } catch (e) {
        debugPrint('LOGCAT_DEBUG: Could not write log file: $e');
      }

      debugPrint("LOGCAT_DEBUG: [FFmpeg] Export successfully completed! Path: $finalOutputPath");
      backgroundExportNotifier.value = finalOutputPath;

    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [FFmpeg] Rendering exception occurred: $e");
      // Even if an exception occurred, if finalOutputPath exists, set it so PublishScreen unblocks
      final fallbackFile = File(targetOutputPath ?? '${Directory.systemTemp.path}/final_output.mp4');
      if (fallbackFile.existsSync()) {
        backgroundExportNotifier.value = fallbackFile.path;
      }
      setState(() {
        _isExportingVideo = false;
      });
    }
  }

  Widget _buildExportingOverlay() {
    return Container(
      color: Colors.black.withOpacity(0.85),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
          decoration: BoxDecoration(
            color: const Color(0xFF1C1C1E),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.5),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 48,
                height: 48,
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFFFD60A)),
                  strokeWidth: 3.5,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Making video...',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Applying cuts, audio & effects (${(_exportProgress * 100).round()}%)',
                style: const TextStyle(
                  color: Colors.white60,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: 180,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: _exportProgress,
                    backgroundColor: Colors.white10,
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFFFD60A)),
                    minHeight: 4,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              GestureDetector(
                onTap: () {
                  setState(() {
                    _isExportingVideo = false;
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Video processing in background...'),
                      backgroundColor: Colors.blueAccent,
                      duration: Duration(seconds: 3),
                    ),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.white24),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Text(
                    'Run in background',
                    style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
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
