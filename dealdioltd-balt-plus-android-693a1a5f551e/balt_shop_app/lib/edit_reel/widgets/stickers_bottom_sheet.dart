import 'package:flutter/material.dart';

class StickersBottomSheet extends StatefulWidget {
  final Map<String, List<String>> categories;
  final Function(String) onStickerSelected;

  const StickersBottomSheet({
    Key? key,
    required this.categories,
    required this.onStickerSelected,
  }) : super(key: key);

  @override
  State<StickersBottomSheet> createState() => _StickersBottomSheetState();
}

class _StickersBottomSheetState extends State<StickersBottomSheet> {
  late String _activeCategory;

  @override
  void initState() {
    super.initState();
    _activeCategory = widget.categories.keys.first;
  }

  @override
  Widget build(BuildContext context) {
    final List<String> currentStickers = widget.categories[_activeCategory] ?? [];
    final bool isEmoji = _activeCategory == 'Emojis';

    return Container(
      height: MediaQuery.of(context).size.height * 0.65,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      decoration: const BoxDecoration(
        color: Color(0xFF1C1C1E),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Drag handle indicator
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Center(
            child: Text(
              'Add Sticker',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 16),
          // Category selector tabs (Horizontal list)
          SizedBox(
            height: 38,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: widget.categories.keys.length,
              itemBuilder: (context, index) {
                final catName = widget.categories.keys.elementAt(index);
                final bool isSelected = catName == _activeCategory;
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      _activeCategory = catName;
                    });
                  },
                  child: Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: isSelected ? const Color(0xFF007AFF) : const Color(0xFF2C2C2E),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Text(
                      catName,
                      style: TextStyle(
                        color: isSelected ? Colors.white : Colors.white70,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          // Stickers grid/list
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.only(bottom: 24),
              physics: const BouncingScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: isEmoji ? 5 : 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: isEmoji ? 1.0 : 2.5,
              ),
              itemCount: currentStickers.length,
              itemBuilder: (context, index) {
                final sticker = currentStickers[index];
                return GestureDetector(
                  onTap: () => widget.onStickerSelected(sticker),
                  child: Container(
                    decoration: isEmoji
                        ? null
                        : BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFEF0028), Color(0xFFFF3355)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white, width: 1.5),
                            boxShadow: const [
                              BoxShadow(
                                color: Colors.black26,
                                blurRadius: 4,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                    child: Center(
                      child: isEmoji
                          ? Text(
                              sticker,
                              style: const TextStyle(fontSize: 36),
                            )
                          : Padding(
                              padding: const EdgeInsets.all(6.0),
                              child: Text(
                                sticker.toUpperCase(),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

typedef _StickersBottomSheet = StickersBottomSheet;
