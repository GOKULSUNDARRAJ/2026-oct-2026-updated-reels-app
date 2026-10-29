part of 'publish_reel_screen.dart';

extension _PublishReelDealModalPart on _PublishReelScreenState {
  void _addHashtagPrompt() {
    showDialog(
      context: context,
      builder: (ctx) {
        final controller = TextEditingController();
        return AlertDialog(
          backgroundColor: const Color(0xFF262626),
          title: const Text('Add Hashtag', style: TextStyle(color: Colors.white)),
          content: TextField(
            controller: controller,
            autofocus: true,
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(
              hintText: 'e.g. #balt #reels',
              hintStyle: TextStyle(color: Colors.white54),
              enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: Colors.white38),
              ),
              focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: Color(0xFF007AFF)),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Colors.white70)),
            ),
            TextButton(
              onPressed: () {
                final tag = controller.text.trim();
                if (tag.isNotEmpty) {
                  setState(() {
                    _captionController.text =
                        '${_captionController.text} ${tag.startsWith('#') ? tag : '#$tag'}'
                            .trim();
                  });
                }
                Navigator.pop(ctx);
              },
              child: const Text(
                'Add',
                style: TextStyle(
                  color: Color(0xFF007AFF),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _showAddDealModal() {
    showDealCreationBottomSheet(
      context: context,
      initialDeal: _selectedDeal,
      onSaveDeal: (dealMap) {
        setState(() {
          _selectedDeal = dealMap;
          _isDealEnabled = true;
        });
      },
      onCancelWhenEmpty: () {
        setState(() {
          _isDealEnabled = false;
        });
      },
    );
  }
}
