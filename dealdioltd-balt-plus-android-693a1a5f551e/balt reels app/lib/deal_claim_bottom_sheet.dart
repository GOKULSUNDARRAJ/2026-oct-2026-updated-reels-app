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
    final title = widget.dealData['dealTitle']?.toString() ?? widget.dealData['title']?.toString() ?? 'Curry, Rice & Naan Deal';
    final product = widget.dealData['buyProduct']?.toString() ?? widget.dealData['productName']?.toString() ?? 'Chicken Tikka Masala';
    final price = widget.dealData['dealPrice']?.toString() ?? widget.dealData['price']?.toString() ?? '£13.99';
    final description = widget.dealData['dealDescription']?.toString() ?? widget.dealData['description']?.toString() ?? '';
    final shopName = widget.dealData['username']?.toString() ?? widget.dealData['name']?.toString() ?? 'Saffron Kitchen';
    final expiry = widget.dealData['dealExpiry']?.toString() ?? '';

    String formattedPrice = price.trim();
    if (formattedPrice.isNotEmpty && !formattedPrice.startsWith('£') && !formattedPrice.startsWith(r'$') && RegExp(r'^\d').hasMatch(formattedPrice)) {
      formattedPrice = '£$formattedPrice';
    }
    if (formattedPrice.isEmpty) formattedPrice = '£13.99';

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(topLeft: Radius.circular(24), topRight: Radius.circular(24)),
      ),
      padding: const EdgeInsets.all(18).copyWith(bottom: MediaQuery.of(context).padding.bottom + 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Drag Handle
          Center(
            child: Container(
              width: 44,
              height: 5,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),

          // Live Customer Preview Card (Matches Merchant Studio Design)
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.grey[200]!),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.06),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top Gradient Card Header
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFF5A200B),
                        Color(0xFF2C0F06),
                      ],
                    ),
                  ),
                  child: Stack(
                    children: [
                      // Sun Graphic Background Accent
                      Positioned(
                        right: -15,
                        top: -15,
                        child: Container(
                          width: 110,
                          height: 110,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFFF1AE3E).withOpacity(0.35),
                            border: Border.all(color: const Color(0xFFBC4C23).withOpacity(0.4), width: 12),
                          ),
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFAD055),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              'LIMITED TIME',
                              style: TextStyle(
                                color: Color(0xFF301807),
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              height: 1.1,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$product · $formattedPrice',
                            style: const TextStyle(
                              color: Color(0xFFF0D8C8),
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Card Body
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0xFFFAF5EF),
                              border: Border.all(color: Colors.grey[200]!),
                            ),
                            child: const Center(
                              child: Icon(
                                Icons.soup_kitchen_outlined,
                                color: Color(0xFFB34B22),
                                size: 20,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  shopName,
                                  style: const TextStyle(
                                    color: Color(0xFF1F291F),
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const Text(
                                  '1.2 miles away · Sponsored deal',
                                  style: TextStyle(
                                    color: Color(0xFF7A8A7A),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        description.isNotEmpty
                            ? description
                            : 'A feast of favourites, made for sharing. $title on $product. Terms apply.',
                        style: const TextStyle(
                          color: Color(0xFF3A4A3A),
                          fontSize: 13,
                          height: 1.3,
                        ),
                      ),
                      if (expiry.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Expiry on: $expiry',
                          style: const TextStyle(
                            color: Color(0xFFE53935),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF2F5F2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: const [
                            Icon(
                              Icons.confirmation_number_outlined,
                              color: Color(0xFF556655),
                              size: 18,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Tap "Claim deal" and add eligible items to your basket',
                                style: TextStyle(
                                  color: Color(0xFF556655),
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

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
          color: const Color(0xFF0B6638), // Dark Green for success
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
            color: const Color(0xFFF05123), // Orange accent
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
