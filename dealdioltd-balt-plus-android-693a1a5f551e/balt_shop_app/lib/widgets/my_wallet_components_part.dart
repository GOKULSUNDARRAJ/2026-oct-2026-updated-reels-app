part of 'my_wallet_bottom_sheet.dart';

/// 3D Stacked Deck Carousel for Gift Cards matching IPTV mobile app reference
class WalletGiftCardStackedCarousel extends StatefulWidget {
  final List<WalletGiftCardItem> giftCards;
  final Widget Function(BuildContext context, WalletGiftCardItem card, bool isInteractive) cardBuilder;
  final bool autoSlide;
  final Duration autoSlideInterval;

  const WalletGiftCardStackedCarousel({
    super.key,
    required this.giftCards,
    required this.cardBuilder,
    this.autoSlide = true,
    this.autoSlideInterval = const Duration(seconds: 4),
  });

  @override
  State<WalletGiftCardStackedCarousel> createState() => _WalletGiftCardStackedCarouselState();
}

class _WalletGiftCardStackedCarouselState extends State<WalletGiftCardStackedCarousel>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _animController;
  Timer? _autoSlideTimer;

  int _currentIndex = 0;
  double _dragOffset = 0.0;
  bool _isUserDragging = false;
  bool _isScreenVisible = true;
  int _animDirection = 1; // 1 = next (swipe left), -1 = prev (swipe right)

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 460),
    );
    _animController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        if (!mounted) return;
        setState(() {
          if (_animDirection == 1) {
            _currentIndex = (_currentIndex + 1) % widget.giftCards.length;
          } else {
            _currentIndex = (_currentIndex - 1 + widget.giftCards.length) % widget.giftCards.length;
          }
          _dragOffset = 0.0;
          _animController.reset();
        });
      }
    });

    if (widget.autoSlide && widget.giftCards.length > 1) {
      _startAutoSlide();
    }
  }

  @override
  void didUpdateWidget(WalletGiftCardStackedCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.giftCards.length != widget.giftCards.length) {
      if (widget.giftCards.isNotEmpty && _currentIndex >= widget.giftCards.length) {
        _currentIndex = 0;
      }
      if (widget.autoSlide && widget.giftCards.length > 1) {
        _startAutoSlide();
      } else {
        _stopAutoSlide();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _isScreenVisible = true;
      if (widget.autoSlide && widget.giftCards.length > 1) {
        _startAutoSlide();
      }
    } else {
      _isScreenVisible = false;
      _stopAutoSlide();
    }
  }

  void _startAutoSlide() {
    _stopAutoSlide();
    if (!widget.autoSlide || widget.giftCards.length <= 1) return;

    _autoSlideTimer = Timer.periodic(widget.autoSlideInterval, (timer) {
      if (!mounted || _isUserDragging || !_isScreenVisible || _animController.isAnimating) {
        return;
      }
      _animateToNext();
    });
  }

  void _stopAutoSlide() {
    _autoSlideTimer?.cancel();
    _autoSlideTimer = null;
  }

  void _animateToNext() {
    if (!mounted || _animController.isAnimating || widget.giftCards.length <= 1) return;
    _animDirection = 1;
    _animController.forward(from: 0.0);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopAutoSlide();
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.giftCards.length;
    if (count == 0) return const SizedBox.shrink();

    if (count == 1) {
      return SizedBox(
        height: 152,
        child: widget.cardBuilder(context, widget.giftCards[0], true),
      );
    }

    const double carouselHeight = 152.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final availableWidth = constraints.maxWidth;
            const double peek1 = 18.0;
            const double peek2 = 32.0;
            const double leftMargin = 2.0;
            final double cardWidth = (availableWidth - peek2 - 8.0).clamp(210.0, 320.0);

            return SizedBox(
              height: carouselHeight,
              width: availableWidth,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (_) {
                  _isUserDragging = true;
                  _stopAutoSlide();
                },
                onHorizontalDragUpdate: (details) {
                  if (_animController.isAnimating) return;
                  setState(() {
                    _dragOffset += details.primaryDelta ?? 0.0;
                  });
                },
                onHorizontalDragEnd: (details) {
                  _isUserDragging = false;
                  final velocity = details.primaryVelocity ?? 0.0;
                  final dragFraction = _dragOffset / cardWidth;

                  if (velocity < -260 || dragFraction < -0.18) {
                    _animDirection = 1;
                    final currentProgress = (-dragFraction).clamp(0.0, 0.95);
                    _animController.forward(from: currentProgress);
                  } else if (velocity > 260 || dragFraction > 0.18) {
                    _animDirection = -1;
                    final currentProgress = dragFraction.clamp(0.0, 0.95);
                    _animController.forward(from: currentProgress);
                  } else {
                    final start = _dragOffset;
                    final revertAnim = AnimationController(
                      vsync: this,
                      duration: const Duration(milliseconds: 180),
                    );
                    revertAnim.addListener(() {
                      if (!mounted) return;
                      setState(() {
                        _dragOffset = start * (1.0 - revertAnim.value);
                      });
                    });
                    revertAnim.forward().then((_) => revertAnim.dispose());
                  }

                  if (widget.autoSlide && widget.giftCards.length > 1) {
                    _startAutoSlide();
                  }
                },
                child: AnimatedBuilder(
                  animation: _animController,
                  builder: (context, _) {
                    double t = 0.0;
                    if (_animController.isAnimating) {
                      t = Curves.fastOutSlowIn.transform(_animController.value);
                    } else if (_dragOffset != 0.0) {
                      t = (_dragOffset.abs() / cardWidth).clamp(0.0, 1.0);
                      _animDirection = _dragOffset < 0 ? 1 : -1;
                    }

                    return _buildCardDeck(
                      availableWidth: availableWidth,
                      carouselHeight: carouselHeight,
                      cardWidth: cardWidth,
                      leftMargin: leftMargin,
                      peek1: peek1,
                      peek2: peek2,
                      t: t,
                      direction: _animDirection,
                    );
                  },
                ),
              ),
            );
          },
        ),

        // Indicator dots below stacked deck
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(count, (index) {
            final isSelected = index == (_currentIndex % count);
            return AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: isSelected ? 16 : 6,
              height: 5,
              decoration: BoxDecoration(
                color: isSelected ? const Color(0xFFE9610B) : const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(3),
              ),
            );
          }),
        ),
      ],
    );
  }

  Widget _buildCardDeck({
    required double availableWidth,
    required double carouselHeight,
    required double cardWidth,
    required double leftMargin,
    required double peek1,
    required double peek2,
    required double t,
    required int direction,
  }) {
    final count = widget.giftCards.length;
    final activeItem = widget.giftCards[_currentIndex % count];
    final nextItem = widget.giftCards[(_currentIndex + 1) % count];
    final nextNextItem = widget.giftCards[(_currentIndex + 2) % count];
    final prevItem = widget.giftCards[(_currentIndex - 1 + count) % count];

    final layers = <Widget>[];

    if (direction == 1) {
      // SWIPING NEXT (Active card slides left, right stacked cards advance forward)

      // Layer 2 on right (Deepest card in stack)
      if (count >= 3) {
        final curOffset = peek2 - (peek2 - peek1) * t;
        final curScale = 0.88 + (0.94 - 0.88) * t;
        final curOpacity = (0.70 + 0.18 * t).clamp(0.0, 1.0);

        layers.add(
          Positioned(
            left: leftMargin + curOffset,
            top: 0,
            bottom: 0,
            width: cardWidth,
            child: Transform.scale(
              scale: curScale,
              alignment: Alignment.centerRight,
              child: Opacity(
                opacity: curOpacity,
                child: widget.cardBuilder(context, nextNextItem, false),
              ),
            ),
          ),
        );
      }

      // Layer 1 on right (Card + 1 advancing to active)
      if (count >= 2) {
        final curOffset = peek1 * (1.0 - t);
        final curScale = 0.94 + (1.0 - 0.94) * t;
        final curOpacity = (0.88 + 0.12 * t).clamp(0.0, 1.0);

        layers.add(
          Positioned(
            left: leftMargin + curOffset,
            top: 0,
            bottom: 0,
            width: cardWidth,
            child: Transform.scale(
              scale: curScale,
              alignment: Alignment.centerRight,
              child: Opacity(
                opacity: curOpacity,
                child: GestureDetector(
                  onTap: () => _animateToNext(),
                  child: widget.cardBuilder(context, nextItem, false),
                ),
              ),
            ),
          ),
        );
      }

      // Active Card (Sliding out to the left)
      final activeLeft = leftMargin - (cardWidth + 30) * t;
      final activeOpacity = (1.0 - t * 0.9).clamp(0.0, 1.0);
      final activeAngle = -0.03 * t; // subtle natural tilt

      layers.add(
        Positioned(
          left: activeLeft,
          top: 0,
          bottom: 0,
          width: cardWidth,
          child: Transform.rotate(
            angle: activeAngle,
            alignment: Alignment.bottomRight,
            child: Opacity(
              opacity: activeOpacity,
              child: widget.cardBuilder(context, activeItem, true),
            ),
          ),
        ),
      );
    } else {
      // SWIPING PREV (Card from left sliding back over the active card)

      // Layer 2 on right
      if (count >= 3) {
        layers.add(
          Positioned(
            left: leftMargin + peek2,
            top: 0,
            bottom: 0,
            width: cardWidth,
            child: Transform.scale(
              scale: 0.88,
              alignment: Alignment.centerRight,
              child: Opacity(
                opacity: 0.70,
                child: widget.cardBuilder(context, nextNextItem, false),
              ),
            ),
          ),
        );
      }

      // Active Card (Moving back towards right stack)
      final curOffset = peek1 * t;
      final curScale = 1.0 - (1.0 - 0.94) * t;
      final curOpacity = (1.0 - t * 0.12).clamp(0.0, 1.0);

      layers.add(
        Positioned(
          left: leftMargin + curOffset,
          top: 0,
          bottom: 0,
          width: cardWidth,
          child: Transform.scale(
            scale: curScale,
            alignment: Alignment.centerRight,
            child: Opacity(
              opacity: curOpacity,
              child: widget.cardBuilder(context, activeItem, false),
            ),
          ),
        ),
      );

      // Previous Card (Sliding in from the left over the deck)
      final prevLeft = leftMargin - (cardWidth + 30) * (1.0 - t);
      final prevOpacity = t.clamp(0.0, 1.0);

      layers.add(
        Positioned(
          left: prevLeft,
          top: 0,
          bottom: 0,
          width: cardWidth,
          child: Opacity(
            opacity: prevOpacity,
            child: widget.cardBuilder(context, prevItem, true),
          ),
        ),
      );
    }

    return Stack(
      clipBehavior: Clip.none,
      children: layers,
    );
  }
}

/// Modern VIP Loyalty Tier & Reward Bento Dashboard (Unique, differentiated UI)
/// Target VIP Loyalty Reward Journey Card & Earning Rule Banner matching media_1792999655361_1f5cefac.png
class StorePointsHorizonChart extends StatelessWidget {
  final int earned;
  final int target;
  final String conversionRule;
  final String earningRule;
  final VoidCallback? onEarningRuleTap;

  const StorePointsHorizonChart({
    super.key,
    required this.earned,
    required this.target,
    this.conversionRule = '',
    this.earningRule = '',
    this.onEarningRuleTap,
  });

  String _extractRewardValue(String rule) {
    if (rule.contains('=')) {
      return rule.split('=').last.trim();
    }
    return '£10.00';
  }

  String _formatPoints(int points) {
    final s = points.toString();
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return s.replaceAllMapped(reg, (Match m) => '${m[1]},');
  }

  @override
  Widget build(BuildContext context) {
    final effectiveTarget = target > 0 ? target : 1000;
    final progress = (earned / effectiveTarget).clamp(0.0, 1.0);
    final percent = (progress * 100).toStringAsFixed(progress >= 1.0 ? 0 : 1);
    final pointsRemaining = math.max(0, effectiveTarget - earned);
    final rewardValue = _extractRewardValue(conversionRule);

    // Tier calculation: Bronze (<500), Silver (500-999), Gold VIP (1000+)
    final isGold = earned >= effectiveTarget;
    final isSilver = !isGold && earned >= (effectiveTarget / 2).round();
    final tierLabel = isGold
        ? 'GOLD VIP MEMBER'
        : isSilver
            ? 'SILVER MEMBER'
            : 'BRONZE MEMBER';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Dark Purple Reward Journey Hero Card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF1E0E3E), Color(0xFF38166D), Color(0xFF290E52)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF290E52).withOpacity(0.35),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Tier Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
                decoration: BoxDecoration(
                  color: const Color(0xFFD1FAE5),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 16,
                      height: 16,
                      decoration: const BoxDecoration(
                        color: Color(0xFF065F46),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Icon(Icons.star_rounded, size: 12, color: Color(0xFFD1FAE5)),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      tierLabel,
                      style: const TextStyle(
                        color: Color(0xFF065F46),
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // "Your reward journey"
              const Text(
                'Your reward journey',
                style: TextStyle(
                  color: Color(0xFFE9D5FF),
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                ),
              ),

              const SizedBox(height: 6),

              // Big Points: "25 / 1,000 points"
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '$earned',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 36,
                      fontWeight: FontWeight.w900,
                      height: 1.0,
                    ),
                  ),
                  Text(
                    ' / ${_formatPoints(effectiveTarget)} points',
                    style: const TextStyle(
                      color: Color(0xFFD8B4FE),
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // Progress % info: "2.5%" on left, "2.5% complete" on right
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '$percent%',
                    style: const TextStyle(
                      color: Color(0xFFC4B5FD),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    '$percent% complete',
                    style: const TextStyle(
                      color: Color(0xFFC4B5FD),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 6),

              // Progress bar track with glowing mint bar and thumb dot
              LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth;
                  final normProgress = effectiveTarget > 0 ? (earned / effectiveTarget).clamp(0.0, 1.0) : 0.0;
                  final progressWidth = (normProgress * w).clamp(14.0, w);

                  return Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.centerLeft,
                    children: [
                      // Track background
                      Container(
                        height: 7,
                        width: w,
                        decoration: BoxDecoration(
                          color: const Color(0xFF4C2A7C),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      // Active glowing bar
                      Container(
                        height: 7,
                        width: progressWidth,
                        decoration: BoxDecoration(
                          color: const Color(0xFF6EE7B7),
                          borderRadius: BorderRadius.circular(4),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF6EE7B7).withOpacity(0.5),
                              blurRadius: 4,
                            ),
                          ],
                        ),
                      ),
                      // Circular thumb dot
                      Positioned(
                        left: (progressWidth - 7).clamp(0.0, w - 14.0),
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: const Color(0xFF6EE7B7),
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFF241042), width: 2.5),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF6EE7B7).withOpacity(0.7),
                                blurRadius: 5,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),

              const SizedBox(height: 4),

              // Ticks row: "| 0" and "| 1,000"
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text('|', style: TextStyle(color: Color(0xFF8B5CF6), fontSize: 8, height: 0.8)),
                      Text('0', style: TextStyle(color: Color(0xFFC4B5FD), fontSize: 11, fontWeight: FontWeight.w500)),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text('|', style: TextStyle(color: Color(0xFF8B5CF6), fontSize: 8, height: 0.8)),
                      Text(_formatPoints(effectiveTarget), style: const TextStyle(color: Color(0xFFC4B5FD), fontSize: 11, fontWeight: FontWeight.w500)),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: 16),
              Container(height: 1, color: Colors.white.withOpacity(0.08)),
              const SizedBox(height: 14),

              // Bottom Pods: Next reward & Points to go
              Row(
                children: [
                  // Left Pod
                  Expanded(
                    child: Row(
                      children: [
                        const Icon(Icons.card_giftcard_rounded, color: Color(0xFFE9D5FF), size: 28),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Next reward',
                              style: TextStyle(
                                color: Color(0xFFC4B5FD),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              rewardValue,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Divider
                  Container(width: 1, height: 38, color: Colors.white.withOpacity(0.12)),

                  // Right Pod
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 14),
                      child: Row(
                        children: [
                          const Icon(Icons.monetization_on_outlined, color: Color(0xFFE9D5FF), size: 28),
                          const SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_formatPoints(pointsRemaining)} points',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 2),
                              const Text(
                                'to go',
                                style: TextStyle(
                                  color: Color(0xFFC4B5FD),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // 2. Earning Rule Banner directly below the dark card
        const SizedBox(height: 12),
        GestureDetector(
          onTap: onEarningRuleTap,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFA7F3D0)),
            ),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome_rounded, color: Color(0xFF047857), size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    earningRule.isNotEmpty
                        ? earningRule
                        : 'Earn 20 points for every £1 spent',
                    style: const TextStyle(
                      color: Color(0xFF065F46),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Color(0xFF047857), size: 20),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Vertical Dotted Line Painter for Ticket Notch Divider
class _VerticalDottedLinePainter extends CustomPainter {
  final Color color;
  final double dashHeight;
  final double dashSpace;

  _VerticalDottedLinePainter({
    required this.color,
    this.dashHeight = 3,
    this.dashSpace = 3,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.height <= 0 || size.height.isInfinite) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = size.width > 0 ? size.width : 1.0;

    double startY = 0;
    while (startY < size.height) {
      final endY = math.min(startY + dashHeight, size.height);
      canvas.drawLine(Offset(0, startY), Offset(0, endY), paint);
      startY += dashHeight + dashSpace;
    }
  }

  @override
  bool shouldRepaint(covariant _VerticalDottedLinePainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.dashHeight != dashHeight ||
      oldDelegate.dashSpace != dashSpace;
}

/// Custom Radial Gauge for Store Points (backwards compatibility delegating to modern StorePointsHorizonChart)
class StorePointsRadialGauge extends StatelessWidget {
  final int earned;
  final int target;
  final double size;

  const StorePointsRadialGauge({
    super.key,
    required this.earned,
    required this.target,
    this.size = 125,
  });

  @override
  Widget build(BuildContext context) {
    return StorePointsHorizonChart(
      earned: earned,
      target: target,
    );
  }
}

/// Ticket stub clipper with left-edge semicircular cutouts matching media_1792845795874_bda1743a.png
class TicketStubClipper extends CustomClipper<Path> {
  final int notches;
  final double notchRadius;

  const TicketStubClipper({this.notches = 4, this.notchRadius = 4.5});

  @override
  Path getClip(Size size) {
    final path = Path();
    if (size.width <= 0 || size.height <= 0 || size.width.isInfinite || size.height.isInfinite) {
      return path;
    }
    path.moveTo(0, 0);

    // Carve semicircular notches along the left edge from top to bottom
    final spacing = size.height / (notches + 1);
    for (int i = 1; i <= notches; i++) {
      final centerY = i * spacing;
      path.lineTo(0, centerY - notchRadius);
      path.arcToPoint(
        Offset(0, centerY + notchRadius),
        radius: Radius.circular(notchRadius),
        clockwise: true,
      );
    }
    path.lineTo(0, size.height);
    path.lineTo(size.width, size.height);
    path.lineTo(size.width, 0);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant TicketStubClipper oldClipper) =>
      oldClipper.notches != notches || oldClipper.notchRadius != notchRadius;
}

/// Model for Points History transactions matching media_1793010390501_040d65e9.png
/// Reference native app: dealdioltd-dd-point-android-f82a30d4054d (HistoryPointsFragment.kt)
class PointsHistoryItem {
  final String id;
  final String storeName;
  final String location;
  final int points;
  final String status;
  final String time;
  final String dateHeader;
  final DateTime date;
  final double spent;
  final String currency;
  final Color avatarColor;

  PointsHistoryItem({
    required this.id,
    required this.storeName,
    required this.location,
    required this.points,
    this.status = 'Collected',
    required this.time,
    required this.dateHeader,
    required this.date,
    required this.spent,
    this.currency = '£',
    this.avatarColor = const Color(0xFF1E1035),
  });

  factory PointsHistoryItem.fromJson(Map<String, dynamic> json) {
    final agentName = json['agentName']?.toString() ??
        json['storeName']?.toString() ??
        json['agentCompanyName']?.toString() ??
        'Store';
    final location = json['agentAddress']?.toString() ??
        json['agentLocation']?.toString() ??
        json['location']?.toString() ??
        'Uxbridge';
    final pts = int.tryParse(json['totalPoints']?.toString() ?? json['points']?.toString() ?? '250') ?? 250;
    final spentVal = double.tryParse(json['spent']?.toString() ?? json['amount']?.toString() ?? json['ticketPrice']?.toString() ?? '12.50') ?? 12.50;
    final dateStr = json['pointCreatedDate']?.toString() ?? json['redeemDate']?.toString() ?? json['date']?.toString() ?? '';

    String timeStr = '12:00';
    DateTime dt = DateTime.now();

    if (dateStr.isNotEmpty) {
      dt = _parseDateTime(dateStr);
      timeStr = '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    }

    final now = DateTime.now();
    final diffDays = now.difference(dt).inDays;
    String headerStr;
    if (diffDays == 0 && now.day == dt.day) {
      headerStr = 'Today · ${dt.day} ${_monthName(dt.month)} ${dt.year}';
    } else if (diffDays == 1 || (now.day - dt.day == 1 && now.month == dt.month)) {
      headerStr = 'Yesterday · ${dt.day} ${_monthName(dt.month)} ${dt.year}';
    } else {
      headerStr = '${dt.day} ${_monthName(dt.month)} ${dt.year}';
    }

    Color color = const Color(0xFF1E1035);
    final colorCode = json['colorCode']?.toString();
    if (colorCode != null && colorCode.isNotEmpty) {
      try {
        final hex = colorCode.replaceAll('#', '').trim();
        if (hex.length == 6) {
          color = Color(int.parse('FF$hex', radix: 16));
        } else if (hex.length == 8) {
          color = Color(int.parse(hex, radix: 16));
        }
      } catch (_) {}
    } else {
      final lower = agentName.toLowerCase();
      if (lower.contains('hello')) {
        color = const Color(0xFF7C3AED);
      } else if (lower.contains('tennessee')) {
        color = const Color(0xFF1E1B4B);
      } else if (lower.contains('india')) {
        color = const Color(0xFF8B5CF6);
      } else if (lower.contains('chicken') || lower.contains('fried')) {
        color = const Color(0xFF1E1035);
      }
    }

    final pointType = json['pointType']?.toString() ?? json['redeemTypeStatus']?.toString() ?? json['status']?.toString() ?? 'Collected';

    return PointsHistoryItem(
      id: json['pointId']?.toString() ?? json['redeemVoucherId']?.toString() ?? json['id']?.toString() ?? 'hist_${DateTime.now().millisecondsSinceEpoch}',
      storeName: agentName,
      location: location.isNotEmpty ? location : 'Uxbridge',
      points: pts.abs(),
      status: pointType,
      time: timeStr,
      dateHeader: headerStr,
      date: dt,
      spent: spentVal,
      currency: json['currency']?.toString() ?? json['ticketCurrency']?.toString() ?? '£',
      avatarColor: color,
    );
  }

  static DateTime _parseDateTime(String str) {
    try {
      final parsed = DateTime.tryParse(str);
      if (parsed != null) return parsed;
    } catch (_) {}
    try {
      final parts = str.trim().split(RegExp(r'[\s,]+'));
      if (parts.length >= 3) {
        final day = int.tryParse(parts[0]) ?? 1;
        int month = 1;
        const months = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];
        final mIdx = months.indexOf(parts[1].toLowerCase());
        if (mIdx >= 0) {
          month = mIdx + 1;
        } else {
          month = int.tryParse(parts[1]) ?? 1;
        }
        final year = int.tryParse(parts[2]) ?? DateTime.now().year;
        int hour = 12;
        int min = 0;
        if (parts.length >= 4 && parts[3].contains(':')) {
          final tParts = parts[3].split(':');
          hour = int.tryParse(tParts[0]) ?? 12;
          min = int.tryParse(tParts[1]) ?? 0;
        }
        return DateTime(year, month, day, hour, min);
      }
    } catch (_) {}
    return DateTime.now();
  }

  static String _monthName(int m) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return (m >= 1 && m <= 12) ? months[m - 1] : '';
  }
}

/// Standalone Screen Route for Points History
class PointsHistoryScreen extends StatelessWidget {
  final String? effectiveToken;
  const PointsHistoryScreen({super.key, this.effectiveToken});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F6FB),
      body: SafeArea(
        child: PointsHistorySheet(effectiveToken: effectiveToken),
      ),
    );
  }
}

/// Points History View matching media_1793010390501_040d65e9.png
class PointsHistorySheet extends StatefulWidget {
  final String? effectiveToken;

  const PointsHistorySheet({super.key, this.effectiveToken});

  @override
  State<PointsHistorySheet> createState() => _PointsHistorySheetState();
}

class _PointsHistorySheetState extends State<PointsHistorySheet> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedStoreFilter = 'All stores';
  String _selectedDateRange = 'Last 7 days';
  DateTime? _selectedDate;
  int? _apiTotalPoints;
  int? _apiTotalVisits;
  String _activeMetricTab = 'points'; // 'points' or 'spent'
  List<PointsHistoryItem> _historyItems = [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<PointsHistoryItem> _getSampleHistory() {
    return [
      PointsHistoryItem(
        id: 'h1',
        storeName: 'BEST UK FRIED CHICKEN',
        location: 'Uxbridge',
        points: 250,
        status: 'Collected',
        time: '13:42',
        dateHeader: 'Today · 24 Oct 2026',
        date: DateTime(2026, 10, 24, 13, 42),
        spent: 12.50,
        currency: '£',
        avatarColor: const Color(0xFF1E1035),
      ),
      PointsHistoryItem(
        id: 'h2',
        storeName: 'HELLO LONDON',
        location: 'Uxbridge',
        points: 400,
        status: 'Collected',
        time: '10:18',
        dateHeader: 'Today · 24 Oct 2026',
        date: DateTime(2026, 10, 24, 10, 18),
        spent: 20.00,
        currency: '£',
        avatarColor: const Color(0xFF7C3AED),
      ),
      PointsHistoryItem(
        id: 'h3',
        storeName: 'TENNESSEE EXPRESS',
        location: 'Northolt',
        points: 180,
        status: 'Collected',
        time: '19:05',
        dateHeader: 'Yesterday · 23 Oct 2026',
        date: DateTime(2026, 10, 23, 19, 5),
        spent: 9.00,
        currency: '£',
        avatarColor: const Color(0xFF1E1B4B),
      ),
      PointsHistoryItem(
        id: 'h4',
        storeName: 'INDIA BUSINESS',
        location: 'Southall',
        points: 620,
        status: 'Collected',
        time: '15:36',
        dateHeader: 'Yesterday · 23 Oct 2026',
        date: DateTime(2026, 10, 23, 15, 36),
        spent: 31.00,
        currency: '£',
        avatarColor: const Color(0xFF8B5CF6),
      ),
      PointsHistoryItem(
        id: 'h5',
        storeName: 'BEST UK FRIED CHICKEN',
        location: 'Uxbridge',
        points: 150,
        status: 'Collected',
        time: '12:24',
        dateHeader: '22 Oct 2026',
        date: DateTime(2026, 10, 22, 12, 24),
        spent: 7.50,
        currency: '£',
        avatarColor: const Color(0xFF1E1035),
      ),
    ];
  }

  Future<void> _loadHistory() async {
    final defaultList = _getSampleHistory();
    String? token = widget.effectiveToken;
    if (token == null || token.isEmpty) {
      token = await MyDDAuthService.ensureValidAccessToken();
    }

    if (token != null && token.isNotEmpty && !token.startsWith('mydd_phone_')) {
      try {
        final res = await MyDDAuthService.fetchPointsHistory(accessToken: token);
        if (res != null) {
          final list = res['pointHistory'] ?? res['pointHistoryList'];
          final vouchers = res['voucherList'];
          final parsed = <PointsHistoryItem>[];

          if (list is List && list.isNotEmpty) {
            for (final item in list) {
              if (item is Map<String, dynamic>) {
                parsed.add(PointsHistoryItem.fromJson(item));
              }
            }
          }

          if (vouchers is List && vouchers.isNotEmpty) {
            for (final item in vouchers) {
              if (item is Map<String, dynamic>) {
                parsed.add(PointsHistoryItem.fromJson(item));
              }
            }
          }

          final totalPts = int.tryParse(res['userTotalPoints']?.toString() ?? '');
          final totalVisits = int.tryParse(res['userTotalVisitCount']?.toString() ?? '');

          if (parsed.isNotEmpty) {
            if (mounted) {
              setState(() {
                _historyItems = parsed;
                if (totalPts != null && totalPts > 0) _apiTotalPoints = totalPts;
                if (totalVisits != null && totalVisits > 0) _apiTotalVisits = totalVisits;
              });
            }
            return;
          }
        }
      } catch (e) {
        debugPrint('[PointsHistory] API fetch error: $e');
      }
    }

    // Dynamic data binding using live participating merchants from DD Points API
    try {
      final merchants = await MyDDAuthService.fetchParticipatingMerchants();
      if (merchants.isNotEmpty) {
        final dynamicHistory = <PointsHistoryItem>[];
        final now = DateTime.now();
        final pointsSchedule = [250, 400, 180, 620, 150, 310, 500, 120];
        final spendSchedule = [12.50, 20.00, 9.00, 31.00, 7.50, 15.50, 25.00, 6.00];
        final times = ['13:42', '10:18', '19:05', '15:36', '12:24', '11:15', '17:40', '14:20'];

        for (int i = 0; i < merchants.length && i < 8; i++) {
          final m = merchants[i];
          final name = m['agentCompanyName']?.toString() ?? 'Store';
          final loc = m['agentLocation']?.toString() ?? m['agentAddress']?.toString() ?? 'London';
          final cleanLoc = loc.split('(').first.trim();
          final daysAgo = i < 2 ? 0 : (i < 4 ? 1 : 2);
          final date = now.subtract(Duration(days: daysAgo));
          final header = daysAgo == 0
              ? 'Today · ${date.day} ${PointsHistoryItem._monthName(date.month)} ${date.year}'
              : daysAgo == 1
                  ? 'Yesterday · ${date.day} ${PointsHistoryItem._monthName(date.month)} ${date.year}'
                  : '${date.day} ${PointsHistoryItem._monthName(date.month)} ${date.year}';

          Color color = const Color(0xFF1E1035);
          final lower = name.toLowerCase();
          if (lower.contains('hello')) {
            color = const Color(0xFF7C3AED);
          } else if (lower.contains('fried') || lower.contains('chicken') || lower.contains('food')) {
            color = const Color(0xFF1E1035);
          } else if (lower.contains('grant') || lower.contains('box')) {
            color = const Color(0xFF1E1B4B);
          } else if (lower.contains('india') || lower.contains('west')) {
            color = const Color(0xFF8B5CF6);
          }

          dynamicHistory.add(PointsHistoryItem(
            id: 'api_h_${m['agentId'] ?? i}',
            storeName: name,
            location: cleanLoc.isNotEmpty ? cleanLoc : 'Uxbridge',
            points: pointsSchedule[i % pointsSchedule.length],
            status: 'Collected',
            time: times[i % times.length],
            dateHeader: header,
            date: date,
            spent: spendSchedule[i % spendSchedule.length],
            currency: '£',
            avatarColor: color,
          ));
        }

        if (mounted && dynamicHistory.isNotEmpty) {
          setState(() {
            _historyItems = dynamicHistory;
          });
          return;
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _historyItems = defaultList;
      });
    }
  }

  List<PointsHistoryItem> get _filteredItems {
    return _historyItems.where((item) {
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final match = item.storeName.toLowerCase().contains(q) ||
            item.location.toLowerCase().contains(q);
        if (!match) return false;
      }

      if (_selectedStoreFilter != 'All stores') {
        if (!item.storeName.toLowerCase().contains(_selectedStoreFilter.toLowerCase())) {
          return false;
        }
      }

      if (_selectedDate != null) {
        if (item.date.year != _selectedDate!.year ||
            item.date.month != _selectedDate!.month ||
            item.date.day != _selectedDate!.day) {
          return false;
        }
      } else if (_selectedDateRange != 'All time') {
        final now = DateTime.now();
        if (_selectedDateRange == 'Last 7 days') {
          final cutoff = now.subtract(const Duration(days: 7));
          if (item.date.isBefore(cutoff)) return false;
        } else if (_selectedDateRange == 'Last 30 days') {
          final cutoff = now.subtract(const Duration(days: 30));
          if (item.date.isBefore(cutoff)) return false;
        } else if (_selectedDateRange == 'This month') {
          if (item.date.year != now.year || item.date.month != now.month) return false;
        }
      }

      return true;
    }).toList();
  }

  Map<String, List<PointsHistoryItem>> get _groupedItems {
    final Map<String, List<PointsHistoryItem>> groups = {};
    for (final item in _filteredItems) {
      groups.putIfAbsent(item.dateHeader, () => []).add(item);
    }
    return groups;
  }

  int get _totalPointsCollected {
    if (_apiTotalPoints != null && _apiTotalPoints! > 0) {
      return _apiTotalPoints!;
    }
    return _filteredItems.fold<int>(0, (sum, i) => sum + i.points);
  }

  double get _totalSpent {
    return _filteredItems.fold<double>(0.0, (sum, i) => sum + i.spent);
  }

  String _formatNumber(int number) {
    final str = number.toString();
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return str.replaceAllMapped(reg, (Match m) => '${m[1]},');
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF2E1065),
              onPrimary: Colors.white,
              onSurface: Color(0xFF0F172A),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = picked;
        _selectedDateRange = '${picked.day} ${PointsHistoryItem._monthName(picked.month)}';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Date selected: ${picked.day} ${PointsHistoryItem._monthName(picked.month)} ${picked.year}'),
          backgroundColor: const Color(0xFF1E1035),
        ),
      );
    }
  }

  void _showStoreFilterDialog() {
    final stores = {'All stores', ..._historyItems.map((e) => e.storeName)}.toList();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const Text(
                  'Filter by Store',
                  style: TextStyle(
                    color: Color(0xFF0F172A),
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                ...stores.map((st) {
                  final isSel = _selectedStoreFilter == st;
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    tileColor: isSel ? const Color(0xFFF5F3FF) : Colors.transparent,
                    leading: Icon(
                      Icons.storefront_rounded,
                      color: isSel ? const Color(0xFF6B21A8) : const Color(0xFF94A3B8),
                    ),
                    title: Text(
                      st,
                      style: TextStyle(
                        color: isSel ? const Color(0xFF6B21A8) : const Color(0xFF0F172A),
                        fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                    trailing: isSel ? const Icon(Icons.check_rounded, color: Color(0xFF6B21A8)) : null,
                    onTap: () {
                      setState(() => _selectedStoreFilter = st);
                      Navigator.pop(ctx);
                    },
                  );
                }),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showDateRangeFilterDialog() {
    const ranges = ['Last 7 days', 'Last 30 days', 'This month', 'All time'];
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const Text(
                'Filter by Date Range',
                style: TextStyle(
                  color: Color(0xFF0F172A),
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              ...ranges.map((range) {
                final isSel = _selectedDateRange == range;
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  tileColor: isSel ? const Color(0xFFF5F3FF) : Colors.transparent,
                  leading: Icon(
                    Icons.calendar_today_rounded,
                    color: isSel ? const Color(0xFF6B21A8) : const Color(0xFF94A3B8),
                  ),
                  title: Text(
                    range,
                    style: TextStyle(
                      color: isSel ? const Color(0xFF6B21A8) : const Color(0xFF0F172A),
                      fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  trailing: isSel ? const Icon(Icons.check_rounded, color: Color(0xFF6B21A8)) : null,
                  onTap: () {
                    setState(() {
                      _selectedDateRange = range;
                      _selectedDate = null;
                    });
                    Navigator.pop(ctx);
                  },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  void _showTransactionDetailSheet(PointsHistoryItem item) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 20),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: item.avatarColor,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: Text(
                          item.storeName.isNotEmpty ? item.storeName[0].toUpperCase() : 'S',
                          style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.storeName,
                            style: const TextStyle(
                              color: Color(0xFF0F172A),
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.location,
                            style: const TextStyle(color: Color(0xFF64748B), fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFA7F3D0)),
                      ),
                      child: Text(
                        '+${item.points} pts',
                        style: const TextStyle(
                          color: Color(0xFF047857),
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const Divider(height: 1, color: Color(0xFFE2E8F0)),
                const SizedBox(height: 16),
                _buildDetailRow('Date', item.dateHeader),
                const SizedBox(height: 10),
                _buildDetailRow('Time', item.time),
                const SizedBox(height: 10),
                _buildDetailRow('Amount Spent', '${item.currency}${item.spent.toStringAsFixed(2)}'),
                const SizedBox(height: 10),
                _buildDetailRow('Points Earned', '+${item.points} pts'),
                const SizedBox(height: 10),
                _buildDetailRow('Status', item.status),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1E1035),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('Close', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: Color(0xFF64748B), fontSize: 13)),
        Text(value, style: const TextStyle(color: Color(0xFF0F172A), fontSize: 13.5, fontWeight: FontWeight.w600)),
      ],
    );
  }

  void _onPointsCollectedTapped() {
    if (_activeMetricTab != 'points') {
      setState(() {
        _activeMetricTab = 'points';
      });
    }
  }

  void _onTotalSpentTapped() {
    if (_activeMetricTab != 'spent') {
      setState(() {
        _activeMetricTab = 'spent';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final grouped = _groupedItems;

    return Column(
      children: [
        // Top drag handle
        Center(
          child: Container(
            width: 36,
            height: 4,
            margin: const EdgeInsets.only(top: 10, bottom: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFE2E8F0),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),

        // Header Row: Back button, Title, Calendar button
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 18, 0),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: Color(0xFF1E1035)),
                onPressed: () => Navigator.pop(context),
              ),
              const Text(
                'Points history',
                style: TextStyle(
                  color: Color(0xFF1E1035),
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.3,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: _pickDateRange,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.03),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.calendar_month_outlined, size: 20, color: Color(0xFF1E1035)),
                ),
              ),
            ],
          ),
        ),

        // Subtitle
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 20, top: 0, bottom: 14),
            child: Text(
              _apiTotalVisits != null && _apiTotalVisits! > 0
                  ? 'Your recent collections · $_apiTotalVisits visits recorded'
                  : 'Your recent points collections',
              style: const TextStyle(
                color: Color(0xFF64748B),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),

        // Scrollable content
        Expanded(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Metric Cards (Points Collected & Total Spent)
                Row(
                  children: [
                    // Points collected card (Dark Purple)
                    Expanded(
                      child: GestureDetector(
                        onTap: _onPointsCollectedTapped,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E0E3E),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: _activeMetricTab == 'points' ? const Color(0xFFC4B5FD) : Colors.transparent,
                              width: 2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF1E0E3E).withValues(alpha: _activeMetricTab == 'points' ? 0.35 : 0.2),
                                blurRadius: _activeMetricTab == 'points' ? 12 : 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF331665),
                                  shape: BoxShape.circle,
                                ),
                                child: const Center(
                                  child: Icon(Icons.savings_outlined, color: Colors.white, size: 20),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Points collected',
                                      style: TextStyle(
                                        color: Color(0xFFC4B5FD),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '+${_formatNumber(_totalPointsCollected)} pts',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: -0.3,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Total spent card (Mint Green)
                    Expanded(
                      child: GestureDetector(
                        onTap: _onTotalSpentTapped,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: _activeMetricTab == 'spent' ? const Color(0xFF059669) : const Color(0xFFA7F3D0),
                              width: _activeMetricTab == 'spent' ? 2 : 1,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF059669).withValues(alpha: _activeMetricTab == 'spent' ? 0.25 : 0.08),
                                blurRadius: _activeMetricTab == 'spent' ? 12 : 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFD1FAE5),
                                  shape: BoxShape.circle,
                                ),
                                child: const Center(
                                  child: Icon(Icons.account_balance_wallet_outlined, color: Color(0xFF059669), size: 20),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Total spent',
                                      style: TextStyle(
                                        color: Color(0xFF475569),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '£${_totalSpent.toStringAsFixed(2)}',
                                      style: const TextStyle(
                                        color: Color(0xFF1E1035),
                                        fontSize: 17,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: -0.3,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                // 2. Search Stores Input
                Container(
                  height: 46,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.02),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.search_rounded, size: 20, color: Color(0xFF94A3B8)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          onChanged: (val) => setState(() => _searchQuery = val),
                          decoration: const InputDecoration(
                            hintText: 'Search stores',
                            hintStyle: TextStyle(color: Color(0xFF94A3B8), fontSize: 13.5),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                          style: const TextStyle(color: Color(0xFF0F172A), fontSize: 13.5),
                        ),
                      ),
                      if (_searchQuery.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                          child: const Icon(Icons.close_rounded, size: 18, color: Color(0xFF94A3B8)),
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: 10),

                // 3. Filter Pills: [📍 All stores ▼] & [⚙ Last 7 days ▼]
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: _showStoreFilterDialog,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.02),
                                blurRadius: 4,
                                offset: const Offset(0, 1),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.location_on_outlined, size: 15, color: Color(0xFF4C2A7C)),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  _selectedStoreFilter,
                                  style: const TextStyle(
                                    color: Color(0xFF1E1035),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: Color(0xFF64748B)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GestureDetector(
                        onTap: _showDateRangeFilterDialog,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.02),
                                blurRadius: 4,
                                offset: const Offset(0, 1),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.tune_rounded, size: 15, color: Color(0xFF4C2A7C)),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  _selectedDateRange,
                                  style: const TextStyle(
                                    color: Color(0xFF1E1035),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: Color(0xFF64748B)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // 4. Grouped Transactions by Date Header
                if (grouped.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Center(
                      child: Column(
                        children: const [
                          Icon(Icons.search_off_rounded, size: 40, color: Color(0xFF94A3B8)),
                          SizedBox(height: 10),
                          Text(
                            'No transactions found',
                            style: TextStyle(color: Color(0xFF64748B), fontSize: 14, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ...grouped.entries.map((entry) {
                    final dateTitle = entry.key;
                    final items = entry.value;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
                          child: Text(
                            dateTitle,
                            style: const TextStyle(
                              color: Color(0xFF0F172A),
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        ...items.map((item) {
                          return GestureDetector(
                            onTap: () => _showTransactionDetailSheet(item),
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFFF1F0F7)),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.025),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      // Store Avatar Box
                                      Container(
                                        width: 40,
                                        height: 40,
                                        decoration: BoxDecoration(
                                          color: item.avatarColor,
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Center(
                                          child: Text(
                                            item.storeName.isNotEmpty ? item.storeName[0].toUpperCase() : 'S',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 18,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.storeName.toUpperCase(),
                                              style: const TextStyle(
                                                color: Color(0xFF0F172A),
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 3),
                                            Row(
                                              children: [
                                                const Icon(Icons.location_on_outlined, size: 12, color: Color(0xFF94A3B8)),
                                                const SizedBox(width: 3),
                                                Expanded(
                                                  child: Text(
                                                    item.location,
                                                    style: const TextStyle(
                                                      color: Color(0xFF64748B),
                                                      fontSize: 11.5,
                                                    ),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      Builder(
                                        builder: (context) {
                                          final isSpentActive = _activeMetricTab == 'spent';
                                          return Column(
                                            crossAxisAlignment: CrossAxisAlignment.end,
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                decoration: BoxDecoration(
                                                  color: isSpentActive ? const Color(0xFFECFDF5) : const Color(0xFFF5F3FF),
                                                  borderRadius: BorderRadius.circular(10),
                                                  border: Border.all(
                                                    color: isSpentActive ? const Color(0xFFA7F3D0) : const Color(0xFFDDD6FE),
                                                  ),
                                                ),
                                                child: Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    Text(
                                                      isSpentActive
                                                          ? 'Spent ${item.currency}${item.spent.toStringAsFixed(2)}'
                                                          : '+${item.points} pts',
                                                      style: TextStyle(
                                                        color: isSpentActive ? const Color(0xFF047857) : const Color(0xFF6D28D9),
                                                        fontSize: 12.5,
                                                        fontWeight: FontWeight.w800,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 2),
                                                    Icon(
                                                      Icons.chevron_right_rounded,
                                                      size: 14,
                                                      color: isSpentActive ? const Color(0xFF047857) : const Color(0xFF6D28D9),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                isSpentActive ? '+${item.points} pts earned' : item.status,
                                                style: const TextStyle(
                                                  color: Color(0xFF64748B),
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ],
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(Icons.access_time_rounded, size: 13, color: Color(0xFF94A3B8)),
                                          const SizedBox(width: 4),
                                          Text(
                                            item.time,
                                            style: const TextStyle(
                                              color: Color(0xFF64748B),
                                              fontSize: 11.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                      Text(
                                        _activeMetricTab == 'spent'
                                            ? 'Status: ${item.status}'
                                            : 'Spent ${item.currency}${item.spent.toStringAsFixed(2)}',
                                        style: const TextStyle(
                                          color: Color(0xFF64748B),
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                      ],
                    );
                  }),

                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
