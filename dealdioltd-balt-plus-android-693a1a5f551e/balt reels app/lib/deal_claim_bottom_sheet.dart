import 'package:flutter/material.dart';

void showDealClaimBottomSheet(BuildContext context, Map<String, dynamic> dealData) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => DealClaimBottomSheet(dealData: dealData),
  );
}

class DealClaimBottomSheet extends StatefulWidget {
  final Map<String, dynamic> dealData;

  const DealClaimBottomSheet({Key? key, required this.dealData}) : super(key: key);

  @override
  State<DealClaimBottomSheet> createState() => _DealClaimBottomSheetState();
}

class _DealClaimBottomSheetState extends State<DealClaimBottomSheet> {
  bool _isClaimed = false;
  double _dragPosition = 0.0;
  final double _buttonWidth = 70.0;
  final double _containerHeight = 58.0;

  @override
  Widget build(BuildContext context) {
    final title = widget.dealData['dealTitle']?.toString() ?? widget.dealData['title']?.toString() ?? 'Special Deal';
    final price = widget.dealData['dealPrice']?.toString() ?? widget.dealData['price']?.toString() ?? '£11.99';
    final originalPrice = widget.dealData['originalPrice']?.toString() ?? '£10.99';
    final buyProduct = widget.dealData['buyProduct']?.toString() ?? '';
    final getProduct = widget.dealData['getProduct']?.toString() ?? '';
    final expiry = widget.dealData['dealExpiry']?.toString() ?? '2026-08-18';
    final imageUrl = widget.dealData['imageUrl']?.toString() ?? widget.dealData['productImage']?.toString() ?? '';

    String cleanPrice(String raw) {
      final s = raw.trim();
      if (s.isEmpty) return '£11.99';
      if (s.startsWith('£') || s.startsWith(r'$') || s.startsWith('€')) return s;
      if (RegExp(r'^\d').hasMatch(s)) return '£$s';
      return s;
    }

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(topLeft: Radius.circular(24), topRight: Radius.circular(24)),
      ),
      padding: const EdgeInsets.all(20).copyWith(bottom: MediaQuery.of(context).padding.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Drag Handle
          Center(
            child: Container(
              width: 44,
              height: 5,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),

          // Old Compact Deal Card (Exact Match to Requested Design)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.grey[200]!),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Left Icon Box
                Container(
                  width: 75,
                  height: 75,
                  decoration: BoxDecoration(
                    color: Colors.grey[100],
                    borderRadius: BorderRadius.circular(16),
                    image: imageUrl.isNotEmpty
                        ? DecorationImage(
                            image: NetworkImage(imageUrl),
                            fit: BoxFit.cover,
                          )
                        : null,
                  ),
                  child: imageUrl.isEmpty
                      ? const Center(
                          child: Icon(
                            Icons.shopping_bag_outlined,
                            color: Color(0xFFFF6B00),
                            size: 38,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 14),

                // Right Details Column
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title.toUpperCase(),
                        style: const TextStyle(
                          color: Color(0xFF0D1B2A),
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                          height: 1.2,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Text(
                            cleanPrice(price),
                            style: const TextStyle(
                              color: Colors.black,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            cleanPrice(originalPrice),
                            style: TextStyle(
                              color: Colors.grey[400],
                              fontSize: 12,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                        ],
                      ),
                      if (buyProduct.isNotEmpty || getProduct.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          buyProduct.isNotEmpty && getProduct.isNotEmpty
                              ? 'Buy: $buyProduct | Get: $getProduct'
                              : (buyProduct.isNotEmpty ? 'Buy: $buyProduct' : 'Get: $getProduct'),
                          style: const TextStyle(
                            color: Color(0xFF007AFF),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      const SizedBox(height: 4),
                      Text(
                        'Expiry on: $expiry',
                        style: const TextStyle(
                          color: Color(0xFFE53935),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Swipe to Claim Action Button
          _buildSwipeWidget(context),
        ],
      ),
    );
  }

  Widget _buildSwipeWidget(BuildContext context) {
    if (_isClaimed) {
      return Container(
        width: double.infinity,
        height: _containerHeight,
        decoration: BoxDecoration(
          color: const Color(0xFF4CAF50),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Icon(Icons.check_circle_outline, color: Colors.white, size: 26),
            SizedBox(width: 8),
            Text(
              "Deal Claimed! 🎉",
              style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxDrag = constraints.maxWidth - _buttonWidth - 4;

        return Container(
          width: double.infinity,
          height: _containerHeight,
          decoration: BoxDecoration(
            color: const Color(0xFFF05123),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Stack(
            children: [
              const Center(
                child: Text(
                  "Swipe to claim deal",
                  style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
              Positioned(
                left: _dragPosition + 2,
                top: 2,
                bottom: 2,
                child: GestureDetector(
                  onHorizontalDragUpdate: (details) {
                    setState(() {
                      _dragPosition += details.delta.dx;
                      if (_dragPosition < 0) _dragPosition = 0;
                      if (_dragPosition > maxDrag) _dragPosition = maxDrag;
                    });
                  },
                  onHorizontalDragEnd: (details) {
                    if (_dragPosition > maxDrag * 0.75) {
                      setState(() {
                        _dragPosition = maxDrag;
                        _isClaimed = true;
                      });
                    } else {
                      setState(() {
                        _dragPosition = 0;
                      });
                    }
                  },
                  child: Container(
                    width: _buttonWidth,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Center(
                      child: Icon(Icons.keyboard_double_arrow_right, color: Color(0xFFF05123), size: 32),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
