import 'dart:io';
import 'dart:convert';

void main() {
  var file = File('lib/home_screen.dart');
  var code = file.readAsStringSync();

  // 1
  code = code.replaceAll(
      "import 'notification_service.dart';",
      "import 'notification_service.dart';\nimport 'deal_claim_bottom_sheet.dart';");

  // 2
  code = code.replaceAll(
      "final caption = reelData['caption'] ?? 'Watch awesome reel!';",
      "String caption = reelData['caption'] ?? 'Watch awesome reel!';\n                                              if (caption.contains('||DEAL_DATA:')) {\n                                                caption = caption.split('||DEAL_DATA:')[0].trim();\n                                              }");

  // 3
  code = code.replaceAll(
      "final captionText = post['caption'] ?? '';",
      "String captionText = post['caption']?.toString() ?? '';\n\n    Map<String, dynamic> dealData = {\n      'dealTitle': post['dealTitle'],\n      'dealDescription': post['dealDescription'],\n      'dealPrice': post['dealPrice'],\n    };\n    if (captionText.contains('||DEAL_DATA:')) {\n      try {\n        final parts = captionText.split('||DEAL_DATA:');\n        captionText = parts[0].trim();\n        final dealJsonStr = parts[1].split('||')[0];\n        final extracted = jsonDecode(dealJsonStr);\n        if (extracted is Map) {\n          dealData['dealTitle'] = extracted['title'];\n          dealData['dealDescription'] = extracted['description'];\n          dealData['dealPrice'] = extracted['price'];\n        }\n      } catch (_) {}\n    }");

  code = code.replaceAll(
      "if (post['dealTitle'] != null && post['dealTitle'].toString().isNotEmpty)",
      "if (dealData['dealTitle'] != null && dealData['dealTitle'].toString().isNotEmpty)");
  code = code.replaceAll(
      "child: DealCardOverlay(post: post),",
      "child: DealCardOverlay(post: dealData),");

  // 4
  code = code.replaceAll(
      "final isPost = widget.reelData['type'] == 'POST';",
      "final isPost = widget.reelData['type'] == 'POST';\n    String captionText = widget.reelData['caption']?.toString() ?? '';\n\n    Map<String, dynamic> dealData = {\n      'dealTitle': widget.reelData['dealTitle'],\n      'dealDescription': widget.reelData['dealDescription'],\n      'dealPrice': widget.reelData['dealPrice'],\n    };\n    if (captionText.contains('||DEAL_DATA:')) {\n      try {\n        final parts = captionText.split('||DEAL_DATA:');\n        captionText = parts[0].trim();\n        final dealJsonStr = parts[1].split('||')[0];\n        final extracted = jsonDecode(dealJsonStr);\n        if (extracted is Map) {\n          dealData['dealTitle'] = extracted['title'];\n          dealData['dealDescription'] = extracted['description'];\n          dealData['dealPrice'] = extracted['price'];\n        }\n      } catch (_) {}\n    }");

  var oldOverlayBlock = '''                  if (widget.reelData['dealTitle'] != null && widget.reelData['dealTitle'].toString().isNotEmpty) ...[
                    DealCardOverlay(post: widget.reelData),
                    const SizedBox(height: 12),
                  ],''';
  code = code.replaceAll(oldOverlayBlock, "");

  var oldCapText = '''                  // Caption Text
                  Text(
                    widget.reelData['caption'] ?? '',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
                    ),
                  ),''';
  var newCapText = '''                  // Caption Text
                  Text(
                    captionText,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
                    ),
                  ),
                  if (dealData['dealTitle'] != null && dealData['dealTitle'].toString().isNotEmpty) ...[
                    const SizedBox(height: 12),
                    DealCardOverlay(post: dealData),
                  ],''';
  code = code.replaceAll(oldCapText, newCapText);

  // 5
  var oldCardStart = '''    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.9),''';
  var newCardStart = '''    return GestureDetector(
      onTap: () {
        showDealClaimBottomSheet(context, post);
      },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.9),''';
  code = code.replaceAll(oldCardStart, newCardStart);

  var oldCardEnd = '''            ),
          ],
        ),
      ),
    );
  }
}

class FeedVideoPlayerCard''';
  var newCardEnd = '''            ),
          ],
        ),
      ),
    ));
  }
}

class FeedVideoPlayerCard''';
  code = code.replaceAll(oldCardEnd, newCardEnd);

  file.writeAsStringSync(code);
}
