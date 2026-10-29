import 'dart:io';
import 'dart:ui' as ui;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import '../models/crop_aspect_ratio.dart';
import 'crop_grid_painter.dart';

class PhotoCropCanvas extends StatefulWidget {
  final String? mediaPath;
  final String? mockUrl;
  final Uint8List? thumbnailBytes;
  final ColorFilter? activeColorFilter;
  final CropAspectRatioPreset cropPreset;
  final bool isFitMode;
  final bool isCropModeActive;
  final Function(int direction)? onSwipeFilter;

  const PhotoCropCanvas({
    super.key,
    required this.mediaPath,
    required this.mockUrl,
    required this.thumbnailBytes,
    required this.activeColorFilter,
    required this.cropPreset,
    required this.isFitMode,
    required this.isCropModeActive,
    this.onSwipeFilter,
  });

  @override
  PhotoCropCanvasState createState() => PhotoCropCanvasState();
}

class PhotoCropCanvasState extends State<PhotoCropCanvas> {
  final GlobalKey _cropBoundaryKey = GlobalKey();
  final TransformationController _transformationController = TransformationController();
  final ValueNotifier<bool> _isInteractingNotifier = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _isInteractingNotifier.dispose();
    _transformationController.dispose();
    super.dispose();
  }

  void resetTransform() {
    _transformationController.value = Matrix4.identity();
  }

  bool get hasTransformChanged =>
      _transformationController.value != Matrix4.identity();

  Future<File?> exportCroppedImage() async {
    try {
      final boundary = _cropBoundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;

      final ui.Image image = await boundary.toImage(pixelRatio: 2.5);
      final ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return null;

      final Uint8List pngBytes = byteData.buffer.asUint8List();
      final tempDir = await getTemporaryDirectory();
      final String filePath = '${tempDir.path}/cropped_post_${DateTime.now().millisecondsSinceEpoch}.png';
      final file = File(filePath);
      await file.writeAsBytes(pngBytes);
      return file;
    } catch (e) {
      debugPrint("Error exporting cropped image: $e");
      return null;
    }
  }

  Widget _buildRawImage(double width, double height) {
    BoxFit fit = widget.isFitMode ? BoxFit.contain : BoxFit.cover;
    if (widget.cropPreset != CropAspectRatioPreset.original && !widget.isFitMode) {
      fit = BoxFit.cover;
    }

    if (widget.mediaPath != null && File(widget.mediaPath!).existsSync()) {
      return Image.file(
        File(widget.mediaPath!),
        fit: fit,
        width: width,
        height: height,
      );
    } else if (widget.thumbnailBytes != null) {
      return Image.memory(
        widget.thumbnailBytes!,
        fit: fit,
        width: width,
        height: height,
      );
    } else {
      return Image.network(
        widget.mockUrl ?? 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=800',
        fit: fit,
        width: width,
        height: height,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double maxWidth = constraints.maxWidth;
        final double maxHeight = constraints.maxHeight;

        double targetWidth = maxWidth;
        double targetHeight = maxHeight;

        final double? presetRatio = widget.cropPreset.ratio;
        if (presetRatio != null) {
          if (presetRatio == 1.0) {
            // Square (1:1)
            final double size = maxWidth < maxHeight ? maxWidth : maxHeight;
            targetWidth = size;
            targetHeight = size;
          } else if (presetRatio < 1.0) {
            // Portrait (4:5)
            targetHeight = maxHeight * 0.94;
            targetWidth = targetHeight * presetRatio;
            if (targetWidth > maxWidth) {
              targetWidth = maxWidth;
              targetHeight = targetWidth / presetRatio;
            }
          } else {
            // Landscape (16:9)
            targetWidth = maxWidth;
            targetHeight = targetWidth / presetRatio;
            if (targetHeight > maxHeight) {
              targetHeight = maxHeight;
              targetWidth = targetHeight * presetRatio;
            }
          }
        }

        return Container(
          width: maxWidth,
          height: maxHeight,
          color: Colors.black,
          child: Center(
            child: SizedBox(
              width: targetWidth,
              height: targetHeight,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // 1. Repaint boundary wrapping the cropped content
                  RepaintBoundary(
                    key: _cropBoundaryKey,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(
                        widget.cropPreset == CropAspectRatioPreset.original ? 0 : 2,
                      ),
                      child: ColoredBox(
                        color: Colors.black,
                        child: ColorFiltered(
                          colorFilter: widget.activeColorFilter ??
                              const ColorFilter.mode(Colors.transparent, BlendMode.dst),
                          child: InteractiveViewer(
                            transformationController: _transformationController,
                            panEnabled: true,
                            scaleEnabled: true,
                            minScale: 0.5,
                            maxScale: 6.0,
                            boundaryMargin: const EdgeInsets.all(400),
                            clipBehavior: Clip.hardEdge,
                            onInteractionStart: (_) {
                              _isInteractingNotifier.value = true;
                            },
                            onInteractionEnd: (_) {
                              _isInteractingNotifier.value = false;
                            },
                            child: SizedBox(
                              width: targetWidth,
                              height: targetHeight,
                              child: _buildRawImage(targetWidth, targetHeight),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // 2. The 3x3 Rule-of-Thirds Grid Overlay (like Instagram crop)
                  IgnorePointer(
                    child: ValueListenableBuilder<bool>(
                      valueListenable: _isInteractingNotifier,
                      builder: (context, isInteracting, _) {
                        final bool showGrid = widget.isCropModeActive || isInteracting;
                        return AnimatedOpacity(
                          duration: const Duration(milliseconds: 150),
                          opacity: showGrid ? 1.0 : 0.0,
                          child: CustomPaint(
                            size: Size(targetWidth, targetHeight),
                            painter: const CropGridPainter(
                              opacity: 1.0,
                              gridColor: Color(0xFF1E293B),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
