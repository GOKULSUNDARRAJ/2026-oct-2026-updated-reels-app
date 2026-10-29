import 'package:flutter/material.dart';

class PostTextOverlayModel {
  String text;
  Color color;
  Offset position;

  PostTextOverlayModel({
    required this.text,
    required this.color,
    required this.position,
  });

  Map<String, dynamic> toMap() => {
    'text': text,
    'color': color,
    'position': position,
  };
}

class PostTextOverlayLayer extends StatelessWidget {
  final List<PostTextOverlayModel> textOverlays;
  final ValueChanged<int>? onRemoveOverlay;
  final Function(int index, Offset newPos)? onUpdatePosition;

  const PostTextOverlayLayer({
    super.key,
    required this.textOverlays,
    this.onRemoveOverlay,
    this.onUpdatePosition,
  });

  @override
  Widget build(BuildContext context) {
    if (textOverlays.isEmpty) {
      return const SizedBox.shrink();
    }
    return Stack(
      children: textOverlays.asMap().entries.map((entry) {
        final index = entry.key;
        final item = entry.value;

        return Positioned(
          left: item.position.dx,
          top: item.position.dy,
          child: GestureDetector(
            onPanUpdate: (details) {
              onUpdatePosition?.call(index, item.position + details.delta);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.55),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white24, width: 0.8),
              ),
              child: Text(
                item.text,
                style: TextStyle(
                  color: item.color,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  shadows: const [
                    Shadow(color: Colors.black, blurRadius: 4),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
