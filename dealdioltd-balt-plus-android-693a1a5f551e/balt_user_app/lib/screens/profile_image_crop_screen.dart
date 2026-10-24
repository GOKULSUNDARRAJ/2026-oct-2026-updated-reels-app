import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
class ProfileImageCropScreen extends StatefulWidget {
  final File imageFile;

  const ProfileImageCropScreen({Key? key, required this.imageFile}) : super(key: key);

  @override
  State<ProfileImageCropScreen> createState() => _ProfileImageCropScreenState();
}

class _ProfileImageCropScreenState extends State<ProfileImageCropScreen> {
  final TransformationController _transformationController = TransformationController();
  final GlobalKey _cropAreaKey = GlobalKey();
  ui.Image? _decodedImage;
  bool _isCropping = false;

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  Future<void> _loadImage() async {
    final bytes = await widget.imageFile.readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    if (mounted) {
      setState(() {
        _decodedImage = frame.image;
      });
    }
  }

  @override
  void dispose() {
    _transformationController.dispose();
    super.dispose();
  }

  Future<void> _cropAndFinish() async {
    if (_decodedImage == null || _isCropping) return;
    setState(() => _isCropping = true);

    try {
      final boundary = _cropAreaKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary != null) {
        final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        if (byteData != null) {
          final croppedBytes = byteData.buffer.asUint8List();
          final tempDir = Directory.systemTemp;
          final croppedFile = File('${tempDir.path}/cropped_avatar_${DateTime.now().millisecondsSinceEpoch}.png');
          await croppedFile.writeAsBytes(croppedBytes);
          if (mounted) {
            Navigator.pop(context, croppedFile);
            return;
          }
        }
      }
    } catch (e) {
      debugPrint("Crop error: $e");
    } finally {
      if (mounted) setState(() => _isCropping = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final cropDiameter = screenSize.width * 0.85;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Crop Profile Photo',
          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
        ),
        actions: [
          if (_isCropping)
            const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 16.0),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                ),
              ),
            )
          else
            IconButton(
              icon: const Icon(Icons.check, color: Color(0xFF007AFF), size: 28),
              onPressed: _cropAndFinish,
            ),
        ],
      ),
      body: _decodedImage == null
          ? const Center(child: CircularProgressIndicator(color: Colors.white))
          : Stack(
              children: [
                Center(
                  child: RepaintBoundary(
                    key: _cropAreaKey,
                    child: SizedBox(
                      width: cropDiameter,
                      height: cropDiameter,
                      child: ClipOval(
                        child: Container(
                          color: Colors.black,
                          child: InteractiveViewer(
                            transformationController: _transformationController,
                            boundaryMargin: const EdgeInsets.all(600),
                            minScale: 0.1,
                            maxScale: 5.0,
                            clipBehavior: Clip.none,
                            child: Center(
                              child: RawImage(
                                image: _decodedImage,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Circular Overlay Mask
                IgnorePointer(
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: CircleCropOverlayPainter(cropSize: cropDiameter),
                  ),
                ),
                // Bottom Quick Controls Bar (Zoom Out, Reset, Zoom In)
                Positioned(
                  bottom: 30,
                  left: 0,
                  right: 0,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.zoom_out_rounded, color: Colors.white, size: 30),
                        tooltip: 'Zoom Out',
                        onPressed: () {
                          final matrix = _transformationController.value.clone();
                          matrix.scale(0.85);
                          _transformationController.value = matrix;
                        },
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.refresh_rounded, color: Colors.white70, size: 20),
                        label: const Text('Reset', style: TextStyle(color: Colors.white70, fontSize: 14)),
                        onPressed: () {
                          _transformationController.value = Matrix4.identity();
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.zoom_in_rounded, color: Colors.white, size: 30),
                        tooltip: 'Zoom In',
                        onPressed: () {
                          final matrix = _transformationController.value.clone();
                          matrix.scale(1.18);
                          _transformationController.value = matrix;
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class CircleCropOverlayPainter extends CustomPainter {
  final double cropSize;

  CircleCropOverlayPainter({required this.cropSize});

  @override
  void paint(Canvas canvas, Size size) {
    final backgroundPaint = Paint()..color = Colors.black.withOpacity(0.70);
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);
    final center = Offset(size.width / 2, size.height / 2);
    final circlePath = Path()..addOval(Rect.fromCircle(center: center, radius: cropSize / 2));
    final outerPath = Path()..addRect(rect);
    final overlayPath = Path.combine(PathOperation.difference, outerPath, circlePath);

    canvas.drawPath(overlayPath, backgroundPaint);

    final borderPaint = Paint()
      ..color = Colors.white70
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(center, cropSize / 2, borderPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
