import 'dart:io';

void main() {
  var file = File('lib/home_screen.dart');
  var code = file.readAsStringSync();

  // Normalize CRLF to LF
  code = code.replaceAll('\r\n', '\n');

  // 1. Add imports
  if (!code.contains("import 'deal_claim_bottom_sheet.dart';")) {
    code = code.replaceAll(
        "import 'notification_service.dart';",
        "import 'notification_service.dart';\nimport 'deal_claim_bottom_sheet.dart';");
  }

  // 2. Share bottom sheet caption extraction
  code = code.replaceAll(
      "final caption = reelData['caption'] ?? 'Watch awesome reel!';",
      "String caption = reelData['caption'] ?? 'Watch awesome reel!';\n                                              if (caption.contains('||DEAL_DATA:')) {\n                                                caption = caption.split('||DEAL_DATA:')[0].trim();\n                                              }");

  // 3. Dynamic Feed Post Parsing
  var oldDynPostStart = "  Widget _buildDynamicFeedPost(Map<String, dynamic> post) {\n    final username = post['username'] ?? 'balt.user';\n    final captionText = post['caption'] ?? '';";
  var newDynPostStart = "  Widget _buildDynamicFeedPost(Map<String, dynamic> post) {\n    final username = post['username'] ?? 'balt.user';\n    String captionText = post['caption']?.toString() ?? '';\n\n    Map<String, dynamic> dealData = {\n      'dealTitle': post['dealTitle'],\n      'dealDescription': post['dealDescription'],\n      'dealPrice': post['dealPrice'],\n    };\n    if (captionText.contains('||DEAL_DATA:')) {\n      try {\n        final parts = captionText.split('||DEAL_DATA:');\n        captionText = parts[0].trim();\n        final dealJsonStr = parts[1].split('||')[0];\n        final extracted = jsonDecode(dealJsonStr);\n        if (extracted is Map) {\n          dealData['dealTitle'] = extracted['title'];\n          dealData['dealDescription'] = extracted['description'];\n          dealData['dealPrice'] = extracted['price'];\n        }\n      } catch (_) {}\n    }";
  code = code.replaceAll(oldDynPostStart, newDynPostStart);

  // 4. Dynamic Feed Post Media Stack
  var oldPostMedia = "        // Post Media\n        AspectRatio(\n          aspectRatio: 9 / 16, // Instagram vertical video ratio\n          child: videoUrl.isNotEmpty\n              ? ClipRRect(\n                  child: FeedVideoPlayerCard(videoUrl: videoUrl),\n                )\n              : (imageUrl.isNotEmpty\n                  ? Image.network(imageUrl, fit: BoxFit.cover)\n                  : Container(color: Colors.grey[300])),\n        ),";
  var newPostMedia = "        // Post Media\n        AspectRatio(\n          aspectRatio: 9 / 16, // Instagram vertical video ratio\n          child: Stack(\n            children: [\n              Positioned.fill(\n                child: videoUrl.isNotEmpty\n                    ? ClipRRect(\n                        child: FeedVideoPlayerCard(videoUrl: videoUrl),\n                      )\n                    : (imageUrl.isNotEmpty\n                        ? Image.network(imageUrl, fit: BoxFit.cover)\n                        : Container(color: Colors.grey[300])),\n              ),\n              if (dealData['dealTitle'] != null && dealData['dealTitle'].toString().isNotEmpty)\n                Positioned(\n                  bottom: 16,\n                  left: 16,\n                  right: 16,\n                  child: DealCardOverlay(post: dealData),\n                ),\n            ],\n          ),\n        ),";
  code = code.replaceAll(oldPostMedia, newPostMedia);

  // 5. ReelPlayer Parsing
  var oldReelPlayerStart = "  @override\n  Widget build(BuildContext context) {\n    final isPost = widget.reelData['type'] == 'POST';";
  var newReelPlayerStart = "  @override\n  Widget build(BuildContext context) {\n    final isPost = widget.reelData['type'] == 'POST';\n    String captionText = widget.reelData['caption']?.toString() ?? '';\n\n    Map<String, dynamic> dealData = {\n      'dealTitle': widget.reelData['dealTitle'],\n      'dealDescription': widget.reelData['dealDescription'],\n      'dealPrice': widget.reelData['dealPrice'],\n    };\n    if (captionText.contains('||DEAL_DATA:')) {\n      try {\n        final parts = captionText.split('||DEAL_DATA:');\n        captionText = parts[0].trim();\n        final dealJsonStr = parts[1].split('||')[0];\n        final extracted = jsonDecode(dealJsonStr);\n        if (extracted is Map) {\n          dealData['dealTitle'] = extracted['title'];\n          dealData['dealDescription'] = extracted['description'];\n          dealData['dealPrice'] = extracted['price'];\n        }\n      } catch (_) {}\n    }";
  code = code.replaceAll(oldReelPlayerStart, newReelPlayerStart);

  // 6. ReelPlayer old deal overlay remove
  var oldReelOverlay = "                  if (widget.reelData['dealTitle'] != null && widget.reelData['dealTitle'].toString().isNotEmpty) ...[\n                    DealCardOverlay(post: widget.reelData),\n                    const SizedBox(height: 12),\n                  ],";
  code = code.replaceAll(oldReelOverlay, "");

  // 7. ReelPlayer caption replacement & deal overlay underneath
  var oldReelCaption = "                  // Caption Text\n                  Text(\n                    widget.reelData['caption'] ?? '',\n                    maxLines: 3,\n                    overflow: TextOverflow.ellipsis,\n                    style: const TextStyle(\n                      color: Colors.white,\n                      fontSize: 14,\n                      shadows: [Shadow(color: Colors.black87, blurRadius: 4)],\n                    ),\n                  ),";
  var newReelCaption = "                  // Caption Text\n                  Text(\n                    captionText,\n                    maxLines: 3,\n                    overflow: TextOverflow.ellipsis,\n                    style: const TextStyle(\n                      color: Colors.white,\n                      fontSize: 14,\n                      shadows: [Shadow(color: Colors.black87, blurRadius: 4)],\n                    ),\n                  ),\n                  if (dealData['dealTitle'] != null && dealData['dealTitle'].toString().isNotEmpty) ...[\n                    const SizedBox(height: 12),\n                    DealCardOverlay(post: dealData),\n                  ],";
  code = code.replaceAll(oldReelCaption, newReelCaption);

  // 8. DealCardOverlay Class definition (if not already appended)
  if (!code.contains("class DealCardOverlay extends StatelessWidget")) {
    var dealOverlayClass = '''

class DealCardOverlay extends StatelessWidget {
  final Map<String, dynamic> post;

  const DealCardOverlay({Key? key, required this.post}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final title = post['dealTitle']?.toString() ?? '';
    final description = post['dealDescription']?.toString() ?? '';
    final price = post['dealPrice']?.toString() ?? '';

    return GestureDetector(
      onTap: () {
        showDealClaimBottomSheet(context, post);
      },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.9),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.15),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
          border: Border.all(color: Colors.white, width: 1.5),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFF3B30).withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.local_offer_rounded, color: Color(0xFFFF3B30), size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.black87,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      description,
                      style: const TextStyle(color: Colors.black54, fontSize: 13),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            if (price.isNotEmpty) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF3B30),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  price,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
''';
    code += dealOverlayClass;
  }

  file.writeAsStringSync(code);
}
