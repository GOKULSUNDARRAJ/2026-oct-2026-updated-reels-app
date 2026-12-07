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
    final double clampedPct = (progress * 100).clamp(0.0, 100.0);
    final percent = clampedPct.toStringAsFixed(progress >= 1.0 ? 0 : 1);
    final double remainingPct = (100.0 - clampedPct).clamp(0.0, 100.0);
    final remainingPercent = remainingPct.toStringAsFixed(
      (remainingPct <= 0.0 || remainingPct >= 100.0) ? 0 : 1,
    );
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
                  Flexible(
                    child: Text(
                      ' / ${_formatPoints(effectiveTarget)} points',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFD8B4FE),
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // Progress % info: e.g. "21.4%" on left, "78.6% remaining" on right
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
                    '$remainingPercent% remaining',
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
                    flex: 4,
                    child: Row(
                      children: [
                        const Icon(Icons.card_giftcard_rounded, color: Color(0xFFE9D5FF), size: 24),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Next reward',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Color(0xFFC4B5FD),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  rewardValue,
                                  maxLines: 1,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 17.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Divider
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    width: 1,
                    height: 36,
                    color: Colors.white.withOpacity(0.12),
                  ),

                  // Right Pod
                  Expanded(
                    flex: 5,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Row(
                        children: [
                          const Icon(Icons.monetization_on_outlined, color: Color(0xFFE9D5FF), size: 24),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    '${_formatPoints(pointsRemaining)} points',
                                    maxLines: 1,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 17.5,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                const Text(
                                  'to go',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Color(0xFFC4B5FD),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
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

/// Model for Points & Voucher History transactions from SPAR / MyDD API (secure/getMyPointsHistory)
class PointsHistoryItem {
  final String id;
  final String storeName;
  final String location;
  final int points;
  final String status;
  final String time;
  final String rawDateTime;
  final String dateHeader;
  final DateTime date;
  final double spent;
  final String currency;
  final Color avatarColor;
  final bool isVoucher;
  final List<Map<String, dynamic>> receiptItems;

  PointsHistoryItem({
    required this.id,
    required this.storeName,
    required this.location,
    required this.points,
    this.status = 'Collected',
    required this.time,
    this.rawDateTime = '',
    required this.dateHeader,
    required this.date,
    required this.spent,
    this.currency = 'Rs',
    this.avatarColor = const Color(0xFF1E1035),
    this.isVoucher = false,
    this.receiptItems = const [],
  });

  factory PointsHistoryItem.fromJson(
    Map<String, dynamic> json, {
    String defaultCurrency = 'Rs',
    bool isVoucher = false,
  }) {
    final agentName = (json['agentName'] ??
            json['storeName'] ??
            json['agentCompanyName'] ??
            'SPAR Store')
        .toString()
        .trim();

    // Extract branch location from agentAddress / agentLocation or after " - " in agentName
    String location = (json['agentAddress'] ?? json['agentLocation'] ?? json['location'] ?? '').toString().trim();
    if (location.isEmpty && agentName.contains(' - ')) {
      location = agentName.split(' - ').last.trim();
    }
    if (location.isEmpty) {
      location = 'SPAR Rewards';
    }

    final pts = int.tryParse((json['totalPoints'] ?? json['points'] ?? '0').toString().replaceAll(',', '').trim()) ?? 0;

    // Parse real receiptHistory items and sum real spent amount + detect real currency ("Rs")
    final List<Map<String, dynamic>> receipts = [];
    double receiptTotal = 0.0;
    String? receiptCurrency;
    final rawReceipts = json['receiptHistory'];
    if (rawReceipts is List && rawReceipts.isNotEmpty) {
      for (final r in rawReceipts) {
        if (r is Map) {
          final rMap = Map<String, dynamic>.from(r);
          receipts.add(rMap);
          final rCurr = (rMap['currency'] ?? '').toString().trim();
          if (receiptCurrency == null && rCurr.isNotEmpty) {
            receiptCurrency = rCurr;
          }
          final priceStr = (rMap['sellingPrice'] ?? rMap['productPrice'] ?? '0')
              .toString()
              .replaceAll(',', '')
              .trim();
          final p = double.tryParse(priceStr) ?? 0.0;
          receiptTotal += p;
        }
      }
    }

    final explicitSpent = double.tryParse(
      (json['ticketPrice'] ?? json['spent'] ?? json['amount'] ?? '').toString().replaceAll(',', '').trim(),
    );
    final double spentVal = explicitSpent ?? receiptTotal;

    final resolvedCurrency = ((json['ticketCurrency']?.toString().trim().isNotEmpty ?? false)
        ? json['ticketCurrency'].toString().trim()
        : (receiptCurrency ??
            ((json['currency']?.toString().trim().isNotEmpty ?? false)
                ? json['currency'].toString().trim()
                : defaultCurrency)));

    final dateStr = (json['pointCreatedDate'] ?? json['redeemDate'] ?? json['date'] ?? '').toString().trim();

    String timeStr = '';
    DateTime dt = DateTime.now();

    if (dateStr.isNotEmpty) {
      dt = _parseDateTime(dateStr);
      timeStr = '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';
    }

    final now = DateTime.now();
    final todayDate = DateTime(now.year, now.month, now.day);
    final itemDate = DateTime(dt.year, dt.month, dt.day);
    final diffDays = todayDate.difference(itemDate).inDays;
    String headerStr;
    if (diffDays == 0) {
      headerStr = 'Today · ${dt.day} ${_monthName(dt.month)} ${dt.year}';
    } else if (diffDays == 1) {
      headerStr = 'Yesterday · ${dt.day} ${_monthName(dt.month)} ${dt.year}';
    } else {
      headerStr = '${dt.day} ${_monthName(dt.month)} ${dt.year}';
    }

    Color color = const Color(0xFFAB33ED);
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
    }

    final pointType = (json['pointType'] ?? json['redeemTypeStatus'] ?? json['status'] ?? (isVoucher ? 'Redeemed' : 'Collected')).toString().trim();

    return PointsHistoryItem(
      id: (json['pointId'] ?? json['redeemVoucherId'] ?? json['id'] ?? 'hist_${DateTime.now().millisecondsSinceEpoch}').toString(),
      storeName: agentName,
      location: location,
      points: pts.abs(),
      status: pointType.isNotEmpty ? pointType : (isVoucher ? 'Redeemed' : 'Collected'),
      time: timeStr,
      rawDateTime: dateStr,
      dateHeader: headerStr,
      date: dt,
      spent: spentVal,
      currency: resolvedCurrency,
      avatarColor: color,
      isVoucher: isVoucher,
      receiptItems: receipts,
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

/// Points History View powered strictly by SPAR API (secure/getMyPointsHistory)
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
  String _selectedDateRange = 'All time';
  DateTime? _selectedDate;
  int? _apiTotalPoints;
  int? _apiTotalVisits;
  double? _apiTotalVoucher;
  String _apiCurrency = 'Rs';
  String _activeMetricTab = 'points'; // 'points' or 'voucher'
  bool _isLoading = true;
  List<PointsHistoryItem> _pointItems = [];
  List<PointsHistoryItem> _voucherItems = [];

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

  Future<void> _loadHistory() async {
    if (mounted) setState(() => _isLoading = true);

    // Always use live SPAR countryId=203 token so both pointHistory and voucherList match SPAR Rewards app
    String? token = await MyDDAuthService.ensureValidAccessToken();
    if (token == null || token.isEmpty) {
      token = widget.effectiveToken;
    }

    final parsedPoints = <PointsHistoryItem>[];
    final parsedVouchers = <PointsHistoryItem>[];
    int? totalPts;
    int? totalVisits;
    double? totalVoucher;
    String detectedCurr = 'Rs';

    if (token != null && token.isNotEmpty) {
      try {
        final res = await MyDDAuthService.fetchPointsHistory(accessToken: token, count: 50);
        if (res != null) {
          final list = res['pointHistory'] ?? res['pointHistoryList'];
          final vouchers = res['voucherList'];

          final rawApiCurr = (res['currency'] ?? '').toString().trim();
          if (rawApiCurr.isNotEmpty && rawApiCurr.toLowerCase() != 'null') {
            detectedCurr = rawApiCurr.toUpperCase() == 'INR'
                ? '₹'
                : (rawApiCurr.toUpperCase() == 'GBP' ? '£' : rawApiCurr);
          }

          // Detect currency from voucher / receipt items (SPAR uses "Rs")
          if (vouchers is List) {
            for (final v in vouchers) {
              if (v is Map && (v['ticketCurrency']?.toString().trim().isNotEmpty ?? false)) {
                detectedCurr = v['ticketCurrency'].toString().trim();
                break;
              }
            }
          }
          if (list is List) {
            for (final item in list) {
              if (item is Map && item['receiptHistory'] is List && (item['receiptHistory'] as List).isNotEmpty) {
                final firstReceipt = (item['receiptHistory'] as List).first;
                if (firstReceipt is Map && (firstReceipt['currency']?.toString().trim().isNotEmpty ?? false)) {
                  detectedCurr = firstReceipt['currency'].toString().trim();
                  break;
                }
              }
            }
          }

          if (list is List && list.isNotEmpty) {
            for (final item in list) {
              if (item is Map) {
                parsedPoints.add(PointsHistoryItem.fromJson(
                  Map<String, dynamic>.from(item),
                  defaultCurrency: detectedCurr,
                  isVoucher: false,
                ));
              }
            }
          }

          if (vouchers is List && vouchers.isNotEmpty) {
            for (final item in vouchers) {
              if (item is Map) {
                parsedVouchers.add(PointsHistoryItem.fromJson(
                  Map<String, dynamic>.from(item),
                  defaultCurrency: detectedCurr,
                  isVoucher: true,
                ));
              }
            }
          }

          totalPts = int.tryParse(res['userTotalPoints']?.toString().replaceAll(',', '') ?? '');
          totalVisits = int.tryParse(res['userTotalVisitCount']?.toString().replaceAll(',', '') ?? '');
          totalVoucher = double.tryParse(res['totalVoucher']?.toString().replaceAll(',', '') ?? '');
        }
      } catch (e) {
        debugPrint('[PointsHistory] SPAR API fetch error: $e');
      }
    }

    if (mounted) {
      setState(() {
        _pointItems = parsedPoints;
        _voucherItems = parsedVouchers;
        _apiCurrency = detectedCurr;
        if (totalPts != null) _apiTotalPoints = totalPts;
        if (totalVisits != null) _apiTotalVisits = totalVisits;
        if (totalVoucher != null) _apiTotalVoucher = totalVoucher;
        _isLoading = false;
      });
    }
  }

  List<PointsHistoryItem> get _activeSourceItems =>
      _activeMetricTab == 'voucher' ? _voucherItems : _pointItems;

  List<PointsHistoryItem> get _filteredItems {
    return _activeSourceItems.where((item) {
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
    return _pointItems.fold<int>(0, (sum, i) => sum + i.points);
  }

  double get _totalVoucherAmount {
    if (_apiTotalVoucher != null) {
      return _apiTotalVoucher!;
    }
    return _voucherItems.fold<double>(0.0, (sum, i) => sum + i.spent);
  }

  String get _displayCurrency {
    if (_voucherItems.isNotEmpty) return _voucherItems.first.currency;
    if (_pointItems.isNotEmpty) return _pointItems.first.currency;
    return _apiCurrency;
  }

  String _formatNumber(int number) {
    final str = number.toString();
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return str.replaceAllMapped(reg, (Match m) => '${m[1]},');
  }

  String _formatAmount(double amount) {
    final fixed = amount.toStringAsFixed(2);
    final parts = fixed.split('.');
    final intPart = parts[0].replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]},',
    );
    return '$intPart.${parts[1]}';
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
    final stores = {'All stores', ..._activeSourceItems.map((e) => e.storeName)}.toList();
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
                        color: item.isVoucher ? const Color(0xFFFEF2F2) : const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: item.isVoucher ? const Color(0xFFFECACA) : const Color(0xFFA7F3D0),
                        ),
                      ),
                      child: Text(
                        item.isVoucher
                            ? '${item.currency}${_formatAmount(item.spent)}'
                            : '+${item.points} pts',
                        style: TextStyle(
                          color: item.isVoucher ? const Color(0xFFDC2626) : const Color(0xFF047857),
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
                if (item.time.isNotEmpty) ...[
                  _buildDetailRow('Time', item.time),
                  const SizedBox(height: 10),
                ],
                if (item.isVoucher) ...[
                  _buildDetailRow('Voucher Value', '${item.currency}${_formatAmount(item.spent)}'),
                  const SizedBox(height: 10),
                ] else ...[
                  if (item.spent > 0) ...[
                    _buildDetailRow('Receipt Total', '${item.currency}${_formatAmount(item.spent)}'),
                    const SizedBox(height: 10),
                  ],
                  _buildDetailRow('Points Earned', '+${item.points} pts'),
                  const SizedBox(height: 10),
                ],
                _buildDetailRow('Status', item.status),
                if (item.receiptItems.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Divider(height: 1, color: Color(0xFFE2E8F0)),
                  const SizedBox(height: 12),
                  Text(
                    'Receipt Items (${item.receiptItems.length})',
                    style: const TextStyle(
                      color: Color(0xFF1E1035),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...item.receiptItems.map((r) {
                    final name = (r['productName'] ?? '').toString().trim();
                    final qty = (r['quantity'] ?? '1').toString().trim();
                    final price = (r['sellingPrice'] ?? r['productPrice'] ?? '0').toString().trim();
                    final curr = (r['currency'] ?? item.currency).toString().trim();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              qty != '1' && qty.isNotEmpty ? '$name (x$qty)' : name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Color(0xFF475569), fontSize: 12.5),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '$curr$price',
                            style: const TextStyle(
                              color: Color(0xFF0F172A),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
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
        _selectedStoreFilter = 'All stores';
      });
    }
  }

  void _onVoucherTabTapped() {
    if (_activeMetricTab != 'voucher') {
      setState(() {
        _activeMetricTab = 'voucher';
        _selectedStoreFilter = 'All stores';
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
                // 1. Metric Cards matching SPAR History (Total Points / Visits & Total Voucher)
                Row(
                  children: [
                    // Total Points & Visits card (Dark Purple -> switches to Points tab)
                    Expanded(
                      child: GestureDetector(
                        onTap: _onPointsCollectedTapped,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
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
                                width: 34,
                                height: 34,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF331665),
                                  shape: BoxShape.circle,
                                ),
                                child: const Center(
                                  child: Icon(Icons.savings_outlined, color: Colors.white, size: 18),
                                ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Total Points',
                                      style: TextStyle(
                                        color: Color(0xFFC4B5FD),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        '${_formatNumber(_totalPointsCollected)} pts',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 16.5,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -0.3,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      '${_apiTotalVisits ?? _pointItems.length} visits',
                                      style: const TextStyle(
                                        color: Color(0xFFD8B4FE),
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),

                    // Total Voucher card (Mint Green -> switches to Voucher tab)
                    Expanded(
                      child: GestureDetector(
                        onTap: _onVoucherTabTapped,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: _activeMetricTab == 'voucher' ? const Color(0xFF059669) : const Color(0xFFA7F3D0),
                              width: _activeMetricTab == 'voucher' ? 2 : 1,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF059669).withValues(alpha: _activeMetricTab == 'voucher' ? 0.25 : 0.08),
                                blurRadius: _activeMetricTab == 'voucher' ? 12 : 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFD1FAE5),
                                  shape: BoxShape.circle,
                                ),
                                child: const Center(
                                  child: Icon(Icons.confirmation_number_outlined, color: Color(0xFF059669), size: 18),
                                ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Total Voucher',
                                      style: TextStyle(
                                        color: Color(0xFF475569),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        '$_displayCurrency${_formatAmount(_totalVoucherAmount)}',
                                        style: const TextStyle(
                                          color: Color(0xFF1E1035),
                                          fontSize: 16.5,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -0.3,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      '${_voucherItems.length} redeemed',
                                      style: const TextStyle(
                                        color: Color(0xFF047857),
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                      ),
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

                const SizedBox(height: 12),

                // 1.5. SPAR-style Points | Voucher Segmented Tab Bar
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEDE9F7),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: _onPointsCollectedTapped,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            decoration: BoxDecoration(
                              color: _activeMetricTab == 'points' ? Colors.white : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: _activeMetricTab == 'points'
                                  ? [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.06),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Center(
                              child: Text(
                                'Points',
                                style: TextStyle(
                                  color: _activeMetricTab == 'points'
                                      ? const Color(0xFF1E0E3E)
                                      : const Color(0xFF64748B),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          onTap: _onVoucherTabTapped,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            decoration: BoxDecoration(
                              color: _activeMetricTab == 'voucher' ? Colors.white : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: _activeMetricTab == 'voucher'
                                  ? [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.06),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Center(
                              child: Text(
                                'Voucher (${_voucherItems.length})',
                                style: TextStyle(
                                  color: _activeMetricTab == 'voucher'
                                      ? const Color(0xFF047857)
                                      : const Color(0xFF64748B),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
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
                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(
                      child: CircularProgressIndicator(color: Color(0xFF4C2A7C)),
                    ),
                  )
                else if (grouped.isEmpty)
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
                                              item.storeName,
                                              style: const TextStyle(
                                                color: Color(0xFF0F172A),
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w800,
                                                height: 1.2,
                                              ),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              item.status,
                                              style: TextStyle(
                                                color: item.isVoucher
                                                    ? const Color(0xFF059669)
                                                    : const Color(0xFF047857),
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                            decoration: BoxDecoration(
                                              color: item.isVoucher
                                                  ? const Color(0xFFECFDF5)
                                                  : const Color(0xFFF5F3FF),
                                              borderRadius: BorderRadius.circular(12),
                                              border: Border.all(
                                                color: item.isVoucher
                                                    ? const Color(0xFFA7F3D0)
                                                    : const Color(0xFFDDD6FE),
                                              ),
                                            ),
                                            child: Text(
                                              item.isVoucher
                                                  ? '${item.currency}${_formatAmount(item.spent)}'
                                                  : '${item.points} pts',
                                              style: TextStyle(
                                                color: item.isVoucher
                                                    ? const Color(0xFF047857)
                                                    : const Color(0xFF6D28D9),
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  const Divider(height: 1, color: Color(0xFFF1F5F9)),
                                  const SizedBox(height: 8),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(Icons.access_time_rounded, size: 13, color: Color(0xFF94A3B8)),
                                          const SizedBox(width: 4),
                                          Text(
                                            item.rawDateTime.isNotEmpty ? item.rawDateTime : item.time,
                                            style: const TextStyle(
                                              color: Color(0xFF64748B),
                                              fontSize: 11.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (!item.isVoucher && item.receiptItems.isNotEmpty)
                                        const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.receipt_long_rounded, size: 14, color: Color(0xFF059669)),
                                            SizedBox(width: 4),
                                            Text(
                                              'Receipt',
                                              style: TextStyle(
                                                color: Color(0xFF059669),
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        )
                                      else
                                        Text(
                                          item.location,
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
