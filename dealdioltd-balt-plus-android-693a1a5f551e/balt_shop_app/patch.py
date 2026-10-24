import sys

with open('lib/home_screen.dart', 'r', encoding='utf-8') as f:
    code = f.read()

# 1. Add import
code = code.replace(
    "import 'notification_service.dart';",
    "import 'notification_service.dart';\nimport 'deal_claim_bottom_sheet.dart';"
)

# 2. Fix share bottom sheet caption
old_share = """                                              final caption = reelData['caption'] ?? 'Watch awesome reel!';"""
new_share = """                                              String caption = reelData['caption'] ?? 'Watch awesome reel!';
                                              if (caption.contains('||DEAL_DATA:')) {
                                                caption = caption.split('||DEAL_DATA:')[0].trim();
                                              }"""
code = code.replace(old_share, new_share)

# 3. Dynamic feed post parsing
old_dyn = """  Widget _buildDynamicFeedPost(Map<String, dynamic> post) {
    final username = post['username'] ?? 'balt.user';
    final captionText = post['caption'] ?? '';
    final videoUrl = post['videoUrl']?.toString() ?? '';
    final imageUrl = post['imageUrl']?.toString() ?? '';
    final userPhoto = post['userPhoto'] ?? 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_100/empty_user.png';

    final location = (post['location'] ?? '').toString();"""
new_dyn = """  Widget _buildDynamicFeedPost(Map<String, dynamic> post) {
    final username = post['username'] ?? 'balt.user';
    String captionText = post['caption']?.toString() ?? '';
    final videoUrl = post['videoUrl']?.toString() ?? '';
    final imageUrl = post['imageUrl']?.toString() ?? '';
    final userPhoto = post['userPhoto'] ?? 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_100/empty_user.png';

    final location = (post['location'] ?? '').toString();

    Map<String, dynamic> dealData = {
      'dealTitle': post['dealTitle'],
      'dealDescription': post['dealDescription'],
      'dealPrice': post['dealPrice'],
    };
    if (captionText.contains('||DEAL_DATA:')) {
      try {
        final parts = captionText.split('||DEAL_DATA:');
        captionText = parts[0].trim();
        final dealJsonStr = parts[1].split('||')[0];
        import json
        final extracted = json.loads(dealJsonStr); # Wait flutter uses jsonDecode, this is dart code inside string
      } catch (_) {}
    }"""
# Let's fix that dart code carefully
new_dyn = """  Widget _buildDynamicFeedPost(Map<String, dynamic> post) {
    final username = post['username'] ?? 'balt.user';
    String captionText = post['caption']?.toString() ?? '';
    final videoUrl = post['videoUrl']?.toString() ?? '';
    final imageUrl = post['imageUrl']?.toString() ?? '';
    final userPhoto = post['userPhoto'] ?? 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_100/empty_user.png';

    final location = (post['location'] ?? '').toString();

    Map<String, dynamic> dealData = {
      'dealTitle': post['dealTitle'],
      'dealDescription': post['dealDescription'],
      'dealPrice': post['dealPrice'],
    };
    if (captionText.contains('||DEAL_DATA:')) {
      try {
        final parts = captionText.split('||DEAL_DATA:');
        captionText = parts[0].trim();
        final dealJsonStr = parts[1].split('||')[0];
        final extracted = jsonDecode(dealJsonStr);
        if (extracted is Map) {
          dealData['dealTitle'] = extracted['title'];
          dealData['dealDescription'] = extracted['description'];
          dealData['dealPrice'] = extracted['price'];
        }
      } catch (_) {}
    }"""
code = code.replace(old_dyn, new_dyn)

# 4. _buildDynamicFeedPost replace post with dealData
code = code.replace(
    "if (post['dealTitle'] != null && post['dealTitle'].toString().isNotEmpty)\n                Positioned(\n                  bottom: 16,\n                  left: 16,\n                  right: 16,\n                  child: DealCardOverlay(post: post),\n                ),",
    "if (dealData['dealTitle'] != null && dealData['dealTitle'].toString().isNotEmpty)\n                Positioned(\n                  bottom: 16,\n                  left: 16,\n                  right: 16,\n                  child: DealCardOverlay(post: dealData),\n                ),"
)

# 5. ReelPlayer parsing
old_reel = """  @override
  Widget build(BuildContext context) {
    final isPost = widget.reelData['type'] == 'POST';"""
new_reel = """  @override
  Widget build(BuildContext context) {
    final isPost = widget.reelData['type'] == 'POST';
    String captionText = widget.reelData['caption']?.toString() ?? '';

    Map<String, dynamic> dealData = {
      'dealTitle': widget.reelData['dealTitle'],
      'dealDescription': widget.reelData['dealDescription'],
      'dealPrice': widget.reelData['dealPrice'],
    };
    if (captionText.contains('||DEAL_DATA:')) {
      try {
        final parts = captionText.split('||DEAL_DATA:');
        captionText = parts[0].trim();
        final dealJsonStr = parts[1].split('||')[0];
        final extracted = jsonDecode(dealJsonStr);
        if (extracted is Map) {
          dealData['dealTitle'] = extracted['title'];
          dealData['dealDescription'] = extracted['description'];
          dealData['dealPrice'] = extracted['price'];
        }
      } catch (_) {}
    }"""
code = code.replace(old_reel, new_reel)

# 6. ReelPlayer old deal overlay remove
old_deal_over = """                  if (widget.reelData['dealTitle'] != null && widget.reelData['dealTitle'].toString().isNotEmpty) ...[
                    DealCardOverlay(post: widget.reelData),
                    const SizedBox(height: 12),
                  ],"""
code = code.replace(old_deal_over, "")

# 7. ReelPlayer caption and deal below it
old_cap = """                  // Caption Text
                  Text(
                    widget.reelData['caption'] ?? '',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
                    ),
                  ),"""
new_cap = """                  // Caption Text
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
                  ],"""
code = code.replace(old_cap, new_cap)

# 8. DealCardOverlay GestureDetector
old_deal_card = """  Widget build(BuildContext context) {
    final title = post['dealTitle']?.toString() ?? '';
    final description = post['dealDescription']?.toString() ?? '';
    final price = post['dealPrice']?.toString() ?? '';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.9),"""
new_deal_card = """  Widget build(BuildContext context) {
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
          color: Colors.white.withOpacity(0.9),"""
code = code.replace(old_deal_card, new_deal_card)

old_deal_end = """            ),
          ],
        ),
      ),
    );
  }
}

class FeedVideoPlayerCard"""
new_deal_end = """            ),
          ],
        ),
      ),
    );
  }
}

class FeedVideoPlayerCard"""
# Just need to add one closing parenthesis for child: Container(
# Wait! Instead of replacing the end, I can just replace child: Row( to child: Row( NO, the container is returned.
# The container ends with ), and then );
# It's better to just do this with regex.
import re
code = re.sub(
    r"(\s+)\),\n\s+\]\,\n\s+\),\n\s+\)\;\n\s+\}\n\}",
    r"\1),\n          ],\n        ),\n      ),\n    );\n  }\n}",
    code
)

with open('lib/home_screen.dart', 'w', encoding='utf-8') as f:
    f.write(code)
print('Done!')
