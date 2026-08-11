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
  final double _containerHeight = 60.0;

  @override
  Widget build(BuildContext context) {
    final title = widget.dealData['dealTitle']?.toString() ?? 'Awesome Deal';
    final description = widget.dealData['dealDescription']?.toString() ?? '';
    final price = widget.dealData['dealPrice']?.toString() ?? '';

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(20)),
      ),
      padding: const EdgeInsets.all(20).copyWith(bottom: MediaQuery.of(context).padding.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            title,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.black87),
          ),
          if (price.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              price,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Color(0xFFE9610B)),
            ),
          ],
          if (description.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              description,
              style: const TextStyle(fontSize: 15, color: Colors.black54),
            ),
          ],
          const SizedBox(height: 32),
          
          // Swipe to Claim Widget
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
          color: const Color(0xFF4CAF50), // Green for success
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Icon(Icons.check_circle_outline, color: Colors.white, size: 28),
            SizedBox(width: 8),
            Text(
              "Claimed Successfully",
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxDrag = constraints.maxWidth - _buttonWidth - 4; // -4 for padding

        return Container(
          width: double.infinity,
          height: _containerHeight,
          decoration: BoxDecoration(
            color: const Color(0xFFF05123), // Orange
            borderRadius: BorderRadius.circular(4),
          ),
          child: Stack(
            children: [
              Center(
                child: Text(
                  "Swipe to claim deal",
                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
              Positioned(
                left: _dragPosition + 2, // small padding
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
                      // Snap back to 0
                      setState(() {
                        _dragPosition = 0;
                      });
                    }
                  },
                  child: Container(
                    width: _buttonWidth,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Center(
                      child: Icon(Icons.keyboard_double_arrow_right, color: Color(0xFFF05123), size: 36),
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
