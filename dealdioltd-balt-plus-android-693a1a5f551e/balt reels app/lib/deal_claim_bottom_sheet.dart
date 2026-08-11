import 'package:flutter/material.dart';
import 'dart:math';
import 'brand_profile_screen.dart';

void showDealClaimBottomSheet(BuildContext context, Map<String, dynamic> dealData) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => DealClaimBottomSheet(dealData: dealData),
  );
}

void _triggerPartyConfettiAnimation(BuildContext context) {
  try {
    OverlayEntry? overlayEntry;
    overlayEntry = OverlayEntry(
      builder: (context) => FullPartyConfettiOverlay(
        onFinished: () {
          overlayEntry?.remove();
        },
      ),
    );
    Overlay.of(context).insert(overlayEntry);
  } catch (e) {
    debugPrint('Confetti overlay error: $e');
  }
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
    final title = widget.dealData['dealTitle']?.toString() ??
        widget.dealData['title']?.toString() ??
        'Curry, Rice & Naan Deal';
    final product = widget.dealData['buyProduct']?.toString() ??
        widget.dealData['productName']?.toString() ??
        widget.dealData['buy_product']?.toString() ??
        'Chicken Tikka Masala';
    final price = widget.dealData['dealPrice']?.toString() ??
        widget.dealData['price']?.toString() ??
        '£13.99';
    final description = widget.dealData['dealDescription']?.toString() ??
        widget.dealData['description']?.toString() ??
        'A feast of favourites, made for sharing. $title on $product. Terms apply.';

    // Dynamic Shop Details
    final rawShop = widget.dealData['username']?.toString() ??
        widget.dealData['userName']?.toString() ??
        widget.dealData['name']?.toString() ??
        widget.dealData['shopName']?.toString();
    final shopName = (rawShop != null && rawShop.trim().isNotEmpty) ? rawShop.trim() : 'Balt Shop';

    final userPhoto = widget.dealData['userPhoto']?.toString() ??
        widget.dealData['user_photo']?.toString() ??
        widget.dealData['profilePic']?.toString() ??
        widget.dealData['user_image']?.toString() ??
        '';

    final rawLocation = widget.dealData['location']?.toString() ??
        widget.dealData['city']?.toString() ??
        '1.2 miles away';
    final locationSub = rawLocation.contains('Sponsored')
        ? rawLocation
        : '$rawLocation · Sponsored deal';

    final expiry = widget.dealData['dealExpiry']?.toString() ?? '';

    String formattedPrice = price.trim();
    if (formattedPrice.isNotEmpty &&
        !formattedPrice.startsWith('£') &&
        !formattedPrice.startsWith(r'$') &&
        RegExp(r'^\d').hasMatch(formattedPrice)) {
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

          // FULL Live Customer Preview Card with Dynamic Shop Details
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.grey[200]!),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top Gradient Header
                Container(
                  padding: const EdgeInsets.only(top: 26, left: 18, right: 18, bottom: 20),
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
                        right: -20,
                        top: -15,
                        child: Container(
                          width: 140,
                          height: 140,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFFF1AE3E).withOpacity(0.35),
                            border: Border.all(color: const Color(0xFFBC4C23).withOpacity(0.4), width: 14),
                          ),
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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
                              fontSize: 22,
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
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Shop Details Row (Avatar + Shop Name + Location Subtitle)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => BrandProfileScreen(
                                brandName: shopName,
                                brandLogo: userPhoto,
                                bio: 'Fresh deals & unique offers from $shopName.',
                                category: 'American- Fried Chicken',
                                phone: '',
                                website: 'www.${shopName.toLowerCase().replaceAll(' ', '')}.com',
                                email: '',
                              ),
                            ),
                          );
                        },
                        child: Row(
                          children: [
                            userPhoto.isNotEmpty
                                ? Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: const Color(0xFFFAF5EF),
                                      border: Border.all(color: Colors.grey[200]!),
                                      image: DecorationImage(
                                        image: NetworkImage(userPhoto),
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  )
                                : Container(
                                    width: 38,
                                    height: 38,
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
                                  Text(
                                    locationSub,
                                    style: const TextStyle(
                                      color: Color(0xFF7A8A7A),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Description Text
                      Text(
                        description,
                        style: const TextStyle(
                          color: Color(0xFF3A4A3A),
                          fontSize: 13,
                          height: 1.4,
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
                      const SizedBox(height: 12),

                      // Coupon Info Action Bar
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
                              size: 20,
                            ),
                            SizedBox(width: 10),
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
      return GestureDetector(
        onTap: () {
          _triggerPartyConfettiAnimation(context);
        },
        child: Container(
          width: double.infinity,
          height: _containerHeight,
          decoration: BoxDecoration(
            color: const Color(0xFF0B6638),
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
                      _triggerPartyConfettiAnimation(context);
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

// FULL PARTY CONFETTI ANIMATION OVERLAY
class ConfettiParticle {
  double x;
  double y;
  double vx;
  double vy;
  double size;
  Color color;
  double rotation;
  double rotationSpeed;
  int shape;

  ConfettiParticle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.size,
    required this.color,
    required this.rotation,
    required this.rotationSpeed,
    required this.shape,
  });
}

class FullPartyConfettiOverlay extends StatefulWidget {
  final VoidCallback? onFinished;

  const FullPartyConfettiOverlay({Key? key, this.onFinished}) : super(key: key);

  @override
  State<FullPartyConfettiOverlay> createState() => _FullPartyConfettiOverlayState();
}

class _FullPartyConfettiOverlayState extends State<FullPartyConfettiOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  final List<ConfettiParticle> _particles = [];
  final Random _random = Random();

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );

    _spawnParticles();

    _controller.addListener(() {
      _updateParticles();
    });

    _controller.forward().then((_) {
      if (mounted && widget.onFinished != null) {
        widget.onFinished!();
      }
    });
  }

  void _spawnParticles() {
    final colors = [
      const Color(0xFFFFD700), // Gold
      const Color(0xFFFF4081), // Pink
      const Color(0xFF00E676), // Emerald Green
      const Color(0xFF00B0FF), // Sky Blue
      const Color(0xFFFF9100), // Orange
      const Color(0xFFD500F9), // Purple
      const Color(0xFFFF1744), // Bright Red
    ];

    // Spawn 120 festive confetti particles bursting upwards
    for (int i = 0; i < 120; i++) {
      final angle = _random.nextDouble() * pi * 0.9 + (pi * 0.05);
      final speed = _random.nextDouble() * 14 + 6;
      _particles.add(
        ConfettiParticle(
          x: 0.5 + (_random.nextDouble() * 0.4 - 0.2),
          y: 0.55,
          vx: cos(angle) * (speed * 0.015),
          vy: -sin(angle) * (speed * 0.024),
          size: _random.nextDouble() * 9 + 6,
          color: colors[_random.nextInt(colors.length)],
          rotation: _random.nextDouble() * pi * 2,
          rotationSpeed: (_random.nextDouble() - 0.5) * 0.25,
          shape: _random.nextInt(4),
        ),
      );
    }
  }

  void _updateParticles() {
    const dt = 0.016;
    const gravity = 0.012;

    setState(() {
      for (var p in _particles) {
        p.x += p.vx;
        p.y += p.vy;
        p.vy += gravity * dt;
        p.vx *= 0.98;
        p.rotation += p.rotationSpeed;
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: ConfettiPainter(particles: _particles),
      ),
    );
  }
}

class ConfettiPainter extends CustomPainter {
  final List<ConfettiParticle> particles;

  ConfettiPainter({required this.particles});

  @override
  void paint(Canvas canvas, Size size) {
    for (var p in particles) {
      final px = p.x * size.width;
      final py = p.y * size.height;

      if (px < -20 || px > size.width + 20 || py > size.height + 50) continue;

      canvas.save();
      canvas.translate(px, py);
      canvas.rotate(p.rotation);

      final paint = Paint()
        ..color = p.color
        ..style = PaintingStyle.fill;

      if (p.shape == 0) {
        canvas.drawCircle(Offset.zero, p.size / 2, paint);
      } else if (p.shape == 1) {
        canvas.drawRect(
          Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.5),
          paint,
        );
      } else if (p.shape == 2) {
        final path = Path();
        path.moveTo(0, -p.size / 2);
        path.lineTo(p.size / 3, 0);
        path.lineTo(0, p.size / 2);
        path.lineTo(-p.size / 3, 0);
        path.close();
        canvas.drawPath(path, paint);
      } else {
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: p.size * 1.3, height: p.size * 0.4),
          paint,
        );
      }

      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant ConfettiPainter oldDelegate) => true;
}
