import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'tutorial_manager.dart';

/// Reusable game-style interactive onboarding tutorial overlay.
///
/// Features:
/// - Semi-transparent dark scrim with a smooth animated spotlight cutout that
///   tracks the live screen position of [step.targetKey] across all screen sizes.
/// - Glowing multi-layer orange halo + sparkling starburst particles around the target.
/// - Animated curved dashed orange arrow from the speech bubble to the target.
/// - Animated cartoon hand tap cursor with pulsing concentric tap ripple rings.
/// - Friendly animated cartoon chef mascot + rounded warm-orange speech bubble.
/// - Pass-through hit testing ONLY inside the highlighted spotlight target so
///   the real underlying widget receives normal taps while the rest of the screen
///   remains dimmed and non-interactive (except Skip / Next / Got It controls).
class OnboardingTutorialOverlay extends StatefulWidget {
  final OnboardingTutorialStep step;
  final VoidCallback onSkip;
  final VoidCallback onPrimaryAction;
  final VoidCallback? onTargetDirectTap;

  const OnboardingTutorialOverlay({
    super.key,
    required this.step,
    required this.onSkip,
    required this.onPrimaryAction,
    this.onTargetDirectTap,
  });

  @override
  State<OnboardingTutorialOverlay> createState() =>
      _OnboardingTutorialOverlayState();
}

class _OnboardingTutorialOverlayState extends State<OnboardingTutorialOverlay>
    with TickerProviderStateMixin {
  final GlobalKey _overlayStackKey = GlobalKey();
  Rect? _targetRect;

  late final AnimationController _entranceController;
  late final AnimationController _loopController;
  late final AnimationController _tapController;
  late final AnimationController _chefBobController;

  late final Animation<double> _fadeIn;
  late final Animation<double> _bubbleScale;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _fadeIn = CurvedAnimation(
      parent: _entranceController,
      curve: Curves.easeOutCubic,
    );
    _bubbleScale = Tween<double>(begin: 0.86, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: Curves.easeOutBack,
      ),
    );

    _loopController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();

    _tapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1250),
    )..repeat();

    _chefBobController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);

    _entranceController.forward();
    _scheduleTargetMeasure();
  }

  @override
  void didUpdateWidget(covariant OnboardingTutorialOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.step.id != widget.step.id ||
        oldWidget.step.targetKey != widget.step.targetKey) {
      _entranceController.forward(from: 0.0);
      _scheduleTargetMeasure();
    }
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _loopController.dispose();
    _tapController.dispose();
    _chefBobController.dispose();
    super.dispose();
  }

  void _scheduleTargetMeasure({int retryCount = 0}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final measured = _measureTargetRect();
      if (measured != null) {
        if (_targetRect == null ||
            (_targetRect!.left - measured.left).abs() > 0.5 ||
            (_targetRect!.top - measured.top).abs() > 0.5 ||
            (_targetRect!.width - measured.width).abs() > 0.5 ||
            (_targetRect!.height - measured.height).abs() > 0.5) {
          setState(() => _targetRect = measured);
        }
      } else if (retryCount < 6) {
        Future.delayed(const Duration(milliseconds: 120), () {
          if (mounted) _scheduleTargetMeasure(retryCount: retryCount + 1);
        });
      }
    });
  }

  Rect? _measureTargetRect() {
    final targetCtx = widget.step.targetKey.currentContext;
    if (targetCtx == null) return null;
    final targetRender = targetCtx.findRenderObject();
    if (targetRender is! RenderBox || !targetRender.hasSize) return null;

    final overlayRender =
        _overlayStackKey.currentContext?.findRenderObject() as RenderBox?;
    final Offset globalTopLeft = targetRender.localToGlobal(Offset.zero);
    final Offset localTopLeft = overlayRender != null
        ? overlayRender.globalToLocal(globalTopLeft)
        : globalTopLeft;

    final Size size = targetRender.size;
    if (size.width <= 0 || size.height <= 0) return null;
    return localTopLeft & size;
  }

  Rect _buildCutoutRect(Rect raw) {
    final pad = widget.step.padding;
    if (widget.step.shape == OnboardingSpotlightShape.circle) {
      // Frame the circular Wallet icon + label warmly like a glowing coin halo
      final double diameter = math.max(raw.width, raw.height) + (pad * 2);
      return Rect.fromCenter(
        center: raw.center,
        width: diameter,
        height: diameter,
      );
    }
    return raw.inflate(pad);
  }

  @override
  Widget build(BuildContext context) {
    // Re-measure whenever layout changes (e.g., screen resize / keyboard / feed settling)
    _scheduleTargetMeasure();

    final Size screenSize = MediaQuery.of(context).size;
    final EdgeInsets safePadding = MediaQuery.of(context).padding;
    final Rect fallbackRect = Rect.fromLTWH(
      18.5,
      safePadding.top + 56,
      70,
      70,
    );
    final Rect activeRawRect = _targetRect ?? fallbackRect;
    final Rect targetCutout = _buildCutoutRect(activeRawRect);

    return FadeTransition(
      opacity: _fadeIn,
      child: TweenAnimationBuilder<Rect?>(
        tween: RectTween(begin: targetCutout, end: targetCutout),
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeInOutCubic,
        builder: (context, animatedRect, _) {
          final Rect cutout = animatedRect ?? targetCutout;
          final bool targetIsOnRight = cutout.center.dx > (screenSize.width * 0.52);

          // Compute speech bubble & chef coordinates dynamically so they adapt to
          // every screen size and never collide with the spotlight or bottom nav.
          final double bubbleWidth =
              math.min(screenSize.width * 0.62, 248.0).clamp(195.0, 255.0);
          final double chefWidth =
              math.min(screenSize.width * 0.42, 162.0).clamp(128.0, 168.0);
          final double chefHeight = chefWidth * 1.24;

          final double contentTop = (cutout.bottom + 84.0)
              .clamp(safePadding.top + 190.0, screenSize.height - chefHeight - 135.0);

          final double bubbleLeft = targetIsOnRight
              ? (screenSize.width - bubbleWidth - 20.0).clamp(16.0, screenSize.width - bubbleWidth - 16.0)
              : (screenSize.width * 0.21).clamp(18.0, screenSize.width - bubbleWidth - 28.0);

          final double chefLeft = targetIsOnRight
              ? 4.0
              : (screenSize.width - chefWidth - 2.0);
          final double chefTop = (contentTop + 34.0)
              .clamp(safePadding.top + 200.0, screenSize.height - chefHeight - 78.0);

          final bool isCircleSpotlight =
              widget.step.shape == OnboardingSpotlightShape.circle;

          // Arrow sweeps from top of speech bubble directly toward bottom of spotlight cutout
          final Offset arrowStart = Offset(
            targetIsOnRight
                ? bubbleLeft + bubbleWidth * 0.62
                : bubbleLeft + bubbleWidth * 0.34,
            contentTop - 6.0,
          );
          final Offset arrowEnd = Offset(
            targetIsOnRight
                ? cutout.center.dx - 10.0
                : cutout.center.dx + (isCircleSpotlight ? 14.0 : 16.0),
            cutout.bottom + (isCircleSpotlight ? 24.0 : 8.0),
          );

          // Hand cursor sits neatly at the bottom-right edge of the spotlight target
          final double handLeft =
              (cutout.right - (isCircleSpotlight ? 22.0 : 28.0))
                  .clamp(12.0, screenSize.width - 68.0);
          final double handTop =
              (cutout.bottom - (isCircleSpotlight ? 22.0 : 26.0))
                  .clamp(safePadding.top + 20.0, screenSize.height - 90.0);

          return _SpotlightPassThroughLayer(
            holeRect: cutout.inflate(4.0),
            onHoleTapDown: widget.onTargetDirectTap,
            child: Stack(
              key: _overlayStackKey,
              fit: StackFit.expand,
              children: [
                // 1. Dark Dimmed Scrim + Glowing Orange Spotlight Cutout + Sparkles
                IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _loopController,
                    builder: (context, _) {
                      return CustomPaint(
                        painter: _SpotlightOverlayPainter(
                          cutoutRect: cutout,
                          shape: widget.step.shape,
                          borderRadius: widget.step.borderRadius,
                          animPhase: _loopController.value,
                        ),
                      );
                    },
                  ),
                ),

                // 2. Animated Curved Dashed Arrow pointing to target
                IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _loopController,
                    builder: (context, _) {
                      return CustomPaint(
                        painter: _AnimatedCurvedArrowPainter(
                          start: arrowStart,
                          end: arrowEnd,
                          curveRight: targetIsOnRight,
                          dashPhase: _loopController.value,
                        ),
                      );
                    },
                  ),
                ),

                // 3. Animated Hand Tap Cursor with Ripple Rings
                Positioned(
                  left: handLeft,
                  top: handTop,
                  child: IgnorePointer(
                    child: _AnimatedHandTapCursor(
                      animation: _tapController,
                    ),
                  ),
                ),

                // 4. Friendly Cartoon Chef Mascot with gentle bobbing animation
                Positioned(
                  left: chefLeft,
                  top: chefTop,
                  width: chefWidth,
                  height: chefHeight,
                  child: IgnorePointer(
                    child: AnimatedBuilder(
                      animation: _chefBobController,
                      builder: (context, child) {
                        final double t = Curves.easeInOutSine.transform(_chefBobController.value);
                        final double dy = (t - 0.5) * 9.0;
                        final double tilt = (t - 0.5) * 0.035;
                        return Transform.translate(
                          offset: Offset(0, dy),
                          child: Transform.rotate(
                            angle: targetIsOnRight ? -tilt : tilt,
                            child: child,
                          ),
                        );
                      },
                      child: Transform(
                        alignment: Alignment.center,
                        transform: targetIsOnRight
                            ? Matrix4.rotationY(math.pi)
                            : Matrix4.identity(),
                        child: Image.asset(
                          'assets/tutorial/chef_mascot.png',
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ),
                ),

                // 5. Game-Style Rounded Speech Bubble + Step Progress + Next/Got It CTA
                Positioned(
                  left: bubbleLeft,
                  top: contentTop,
                  width: bubbleWidth,
                  child: ScaleTransition(
                    scale: _bubbleScale,
                    child: _GameSpeechBubble(
                      step: widget.step,
                      tailOnRight: !targetIsOnRight,
                      onPrimaryAction: () {
                        HapticFeedback.lightImpact();
                        widget.onPrimaryAction();
                      },
                    ),
                  ),
                ),

                // 6. Top-Right "Skip Tutorial" Button (always interactive)
                Positioned(
                  top: safePadding.top + 10,
                  right: 16,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.onSkip();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xCC18181B),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.25),
                          width: 1.0,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.25),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Skip Tutorial',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.1,
                            ),
                          ),
                          SizedBox(width: 4),
                          Icon(
                            Icons.close_rounded,
                            color: Colors.white70,
                            size: 14,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Custom RenderObject layer that lets taps inside [holeRect] pass directly
/// through to the real underlying HomeScreen UI widget, while absorbing all
/// taps everywhere else on the dimmed scrim (except interactive overlay buttons).
class _SpotlightPassThroughLayer extends SingleChildRenderObjectWidget {
  final Rect holeRect;
  final VoidCallback? onHoleTapDown;

  const _SpotlightPassThroughLayer({
    required this.holeRect,
    this.onHoleTapDown,
    required super.child,
  });

  @override
  _RenderSpotlightPassThrough createRenderObject(BuildContext context) {
    return _RenderSpotlightPassThrough(
      holeRect: holeRect,
      onHoleTapDown: onHoleTapDown,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderSpotlightPassThrough renderObject,
  ) {
    renderObject
      ..holeRect = holeRect
      ..onHoleTapDown = onHoleTapDown;
  }
}

class _RenderSpotlightPassThrough extends RenderProxyBox {
  Rect holeRect;
  VoidCallback? onHoleTapDown;

  _RenderSpotlightPassThrough({
    required this.holeRect,
    this.onHoleTapDown,
  });

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    // Allow direct interaction ONLY inside the spotlight cutout hole
    if (holeRect.contains(position)) {
      return false;
    }
    // Check interactive overlay buttons (Skip, Next, Got It) first
    if (child != null && child!.hitTest(result, position: position)) {
      return true;
    }
    // Absorb all other taps on the dimmed scrim so background UI is locked
    result.add(BoxHitTestEntry(this, position));
    return true;
  }
}

/// Draws the dimmed dark overlay with an exact punched cutout, glowing warm
/// orange/amber multi-ring spotlight, and animated golden starburst sparkles.
class _SpotlightOverlayPainter extends CustomPainter {
  final Rect cutoutRect;
  final OnboardingSpotlightShape shape;
  final double borderRadius;
  final double animPhase;

  const _SpotlightOverlayPainter({
    required this.cutoutRect,
    required this.shape,
    required this.borderRadius,
    required this.animPhase,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final double pulse = 0.5 + 0.5 * math.sin(animPhase * math.pi * 2);
    final Path fullPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));

    final Rect effectiveRect = shape == OnboardingSpotlightShape.circle
        ? Rect.fromCircle(
            center: cutoutRect.center,
            radius: cutoutRect.shortestSide * 0.5,
          )
        : cutoutRect;

    final Path cutoutPath = Path();
    if (shape == OnboardingSpotlightShape.circle) {
      cutoutPath.addOval(effectiveRect);
    } else {
      cutoutPath.addRRect(
        RRect.fromRectAndRadius(effectiveRect, Radius.circular(borderRadius)),
      );
    }

    // 1. Dark transparent overlay with punched-out transparent spotlight window
    final Path scrimPath = Path.combine(
      PathOperation.difference,
      fullPath,
      cutoutPath,
    );
    final Paint scrimPaint = Paint()
      ..color = const Color(0xBA090A0F)
      ..style = PaintingStyle.fill;
    canvas.drawPath(scrimPath, scrimPaint);

    // 2. Clean outer glowing red radial bloom (stays crisp & unclipped on edges)
    final Paint outerGlowPaint = Paint()
      ..color = Color.lerp(
        const Color(0xB8EF0028),
        const Color(0xE8FF3355),
        pulse,
      )!
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10.0 + (pulse * 3.0)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10.0);
    canvas.drawPath(cutoutPath, outerGlowPaint);

    // 3. Vibrant inner glow ring
    final Paint midGlowPaint = Paint()
      ..color = const Color(0xFFFF4D6A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0);
    canvas.drawPath(cutoutPath, midGlowPaint);

    // 4. Crisp luminous border around the highlighted element
    final Paint ringPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFFFFF0F2),
          Color(0xFFFF4D6A),
          Color(0xFFFF3355),
          Color(0xFFFFE6EA),
        ],
      ).createShader(effectiveRect.inflate(6))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0;
    canvas.drawPath(cutoutPath, ringPaint);

    // 5. Subtle golden starburst light rays & sparkling dots around the spotlight
    final Offset center = effectiveRect.center;
    final double rx = effectiveRect.width * 0.5 + 5.0;
    final double ry = effectiveRect.height * 0.5 + 5.0;

    final Paint rayPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    const int rayCount = 12;
    for (int i = 0; i < rayCount; i++) {
      final double angle =
          (i * (2 * math.pi / rayCount)) + (animPhase * 0.35);
      final double twinkle =
          0.35 + 0.65 * (0.5 + 0.5 * math.sin((animPhase * 2 * math.pi) + i * 1.4));
      final double rayLen = 6.0 + (i.isEven ? 6.0 : 3.0) * twinkle;

      final Offset p1 = Offset(
        center.dx + math.cos(angle) * (rx + 2),
        center.dy + math.sin(angle) * (ry + 2),
      );
      final Offset p2 = Offset(
        center.dx + math.cos(angle) * (rx + 2 + rayLen),
        center.dy + math.sin(angle) * (ry + 2 + rayLen),
      );

      rayPaint
        ..color = const Color(0xFFFFD54F).withValues(alpha: 0.72 * twinkle)
        ..strokeWidth = i.isEven ? 2.0 : 1.3;
      canvas.drawLine(p1, p2, rayPaint);
    }

    // Floating warm sparkle dots
    final Paint dotPaint = Paint()..style = PaintingStyle.fill;
    for (int i = 0; i < 6; i++) {
      final double angle = (i * math.pi / 3) - (animPhase * 0.6);
      final double twinkle =
          0.3 + 0.7 * (0.5 + 0.5 * math.sin((animPhase * 2 * math.pi) + i * 2.1));
      final Offset pos = Offset(
        center.dx + math.cos(angle) * (rx + 14 + twinkle * 5),
        center.dy + math.sin(angle) * (ry + 14 + twinkle * 5),
      );
      dotPaint.color = const Color(0xFFFFF176).withValues(alpha: 0.85 * twinkle);
      canvas.drawCircle(pos, 2.0 + twinkle * 1.2, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SpotlightOverlayPainter oldDelegate) {
    return oldDelegate.cutoutRect != cutoutRect ||
        oldDelegate.shape != shape ||
        oldDelegate.borderRadius != borderRadius ||
        oldDelegate.animPhase != animPhase;
  }
}

/// Animated curved dotted/dashed orange arrow sweeping smoothly from the
/// speech bubble up to the highlighted target element.
class _AnimatedCurvedArrowPainter extends CustomPainter {
  final Offset start;
  final Offset end;
  final bool curveRight;
  final double dashPhase;

  const _AnimatedCurvedArrowPainter({
    required this.start,
    required this.end,
    required this.curveRight,
    required this.dashPhase,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final Offset mid = Offset(
      (start.dx + end.dx) * 0.5 + (curveRight ? -38.0 : 38.0),
      (start.dy + end.dy) * 0.5 + 4.0,
    );

    final Path path = Path()
      ..moveTo(start.dx, start.dy)
      ..quadraticBezierTo(mid.dx, mid.dy, end.dx, end.dy);

    final ui.PathMetrics metrics = path.computeMetrics();
    final Paint glowPaint = Paint()
      ..color = const Color(0x99EF0028)
      ..strokeWidth = 6.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0);

    final Paint dashPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [
          Color(0xFFFF3355),
          Color(0xFFFF99AA),
          Color(0xFFFFE6EA),
        ],
      ).createShader(Rect.fromPoints(start, end).inflate(20))
      ..strokeWidth = 3.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const double dashLen = 9.0;
    const double gapLen = 7.0;
    const double stride = dashLen + gapLen;
    final double offset = (dashPhase * stride * 2) % stride;

    for (final metric in metrics) {
      final double totalLen = metric.length;
      if (totalLen < 12) continue;

      final double usableLen = totalLen - 6.0;
      double dist = offset;
      while (dist < usableLen) {
        final double endDist = math.min(dist + dashLen, usableLen);
        final Path segment = metric.extractPath(dist, endDist);
        canvas.drawPath(segment, glowPaint);
        canvas.drawPath(segment, dashPaint);
        dist += stride;
      }

      // Draw crisp directional arrowhead at the tip
      final ui.Tangent? tangent = metric.getTangentForOffset(totalLen);
      if (tangent != null) {
        final Offset tip = tangent.position;
        final double angle = math.atan2(tangent.vector.dy, tangent.vector.dx);
        const double headLen = 12.0;
        const double headSpread = 0.52;

        final Path headPath = Path()
          ..moveTo(
            tip.dx - headLen * math.cos(angle - headSpread),
            tip.dy - headLen * math.sin(angle - headSpread),
          )
          ..lineTo(tip.dx, tip.dy)
          ..lineTo(
            tip.dx - headLen * math.cos(angle + headSpread),
            tip.dy - headLen * math.sin(angle + headSpread),
          );
        canvas.drawPath(headPath, glowPaint);
        canvas.drawPath(
          headPath,
          Paint()
            ..color = const Color(0xFFFFB3C0)
            ..strokeWidth = 3.4
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AnimatedCurvedArrowPainter oldDelegate) {
    return oldDelegate.start != start ||
        oldDelegate.end != end ||
        oldDelegate.curveRight != curveRight ||
        oldDelegate.dashPhase != dashPhase;
  }
}

/// Animated cartoon pointer hand cursor demonstrating a tap with pulsing
/// concentric ripple rings (crisp vector at any display density).
class _AnimatedHandTapCursor extends StatelessWidget {
  final Animation<double> animation;

  const _AnimatedHandTapCursor({required this.animation});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 68,
      height: 68,
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          final double v = animation.value;
          // Press phase 0.0..0.32 -> tap down; 0.32..0.75 -> release + ripple expand
          double press = 0.0;
          if (v < 0.25) {
            press = Curves.easeInOut.transform(v / 0.25);
          } else if (v < 0.48) {
            press = 1.0 - Curves.easeOut.transform((v - 0.25) / 0.23);
          }

          final double rippleProgress =
              v >= 0.20 ? ((v - 0.20) / 0.72).clamp(0.0, 1.0) : 0.0;

          final double dx = -press * 4.5;
          final double dy = -press * 5.0;
          final double scale = 1.0 - (press * 0.09);

          return Stack(
            clipBehavior: Clip.none,
            children: [
              // Expanding concentric tap ripple rings right under fingertip
              if (rippleProgress > 0.0 && rippleProgress < 1.0)
                Positioned(
                  left: -6,
                  top: -6,
                  width: 36,
                  height: 36,
                  child: CustomPaint(
                    painter: _TapRipplePainter(progress: rippleProgress),
                  ),
                ),

              // White cartoon pointer hand with dark outline
              Positioned(
                left: 6,
                top: 4,
                child: Transform.translate(
                  offset: Offset(dx, dy),
                  child: Transform.scale(
                    scale: scale,
                    alignment: Alignment.topLeft,
                    child: CustomPaint(
                      size: const Size(48, 52),
                      painter: _CartoonPointerHandPainter(),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TapRipplePainter extends CustomPainter {
  final double progress;
  const _TapRipplePainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = Offset(size.width * 0.5, size.height * 0.5);
    final double r1 = 5.0 + (progress * 15.0);
    final double alpha1 = (1.0 - progress).clamp(0.0, 1.0);

    canvas.drawCircle(
      c,
      r1,
      Paint()
        ..color = const Color(0xFFFF99AA).withValues(alpha: alpha1 * 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );

    final double p2 = ((progress - 0.22) / 0.78).clamp(0.0, 1.0);
    if (p2 > 0.0) {
      final double r2 = 4.0 + (p2 * 13.0);
      final double alpha2 = (1.0 - p2).clamp(0.0, 1.0);
      canvas.drawCircle(
        c,
        r2,
        Paint()
          ..color = Colors.white.withValues(alpha: alpha2 * 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TapRipplePainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _CartoonPointerHandPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    // Slight natural angle pointing up-left toward the target
    canvas.rotate(-0.22);
    canvas.translate(-4, 6);

    final Path hand = Path()
      // Index finger pointing up
      ..moveTo(14, 19)
      ..lineTo(14, 5)
      ..arcToPoint(const Offset(21.5, 5), radius: const Radius.circular(3.8))
      ..lineTo(21.5, 16)
      // Middle finger curled
      ..arcToPoint(const Offset(28, 16.5), radius: const Radius.circular(3.3))
      ..lineTo(28, 19.5)
      // Ring finger curled
      ..arcToPoint(const Offset(34, 19.5), radius: const Radius.circular(3.0))
      ..lineTo(34, 22)
      // Pinky finger curled
      ..arcToPoint(const Offset(39.5, 23), radius: const Radius.circular(2.8))
      ..lineTo(39.5, 31.5)
      ..quadraticBezierTo(39.5, 42, 28, 43)
      ..lineTo(20, 43)
      ..quadraticBezierTo(13, 42, 10, 35)
      // Thumb sticking out to the left
      ..lineTo(4.5, 27.5)
      ..arcToPoint(const Offset(10, 22.5), radius: const Radius.circular(3.5))
      ..lineTo(14, 26)
      ..close();

    // Subtle drop shadow
    canvas.drawPath(
      hand.shift(const Offset(1.5, 3.0)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.32)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5),
    );

    // Crisp white fill
    canvas.drawPath(
      hand,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.fill,
    );

    // Bold comic dark outline
    final Paint strokePaint = Paint()
      ..color = const Color(0xFF111827)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(hand, strokePaint);

    // Finger knuckle separation lines
    final Paint detailPaint = Paint()
      ..color = const Color(0xFF111827)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(21.5, 16.5), const Offset(21.5, 25), detailPaint);
    canvas.drawLine(const Offset(28, 19.5), const Offset(28, 26.5), detailPaint);
    canvas.drawLine(const Offset(34, 22), const Offset(34, 28), detailPaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Game-style cream-to-white rounded speech bubble with warm orange glow
/// border, directional speech pointer tail toward the chef, and step CTA button.
class _GameSpeechBubble extends StatelessWidget {
  final OnboardingTutorialStep step;
  final bool tailOnRight;
  final VoidCallback onPrimaryAction;

  const _GameSpeechBubble({
    required this.step,
    required this.tailOnRight,
    required this.onPrimaryAction,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Speech bubble directional tail pointing toward the chef
        Positioned(
          bottom: -11,
          right: tailOnRight ? 36 : null,
          left: tailOnRight ? null : 36,
          child: Transform(
            alignment: Alignment.center,
            transform: tailOnRight ? Matrix4.identity() : Matrix4.rotationY(math.pi),
            child: CustomPaint(
              size: const Size(24, 16),
              painter: _SpeechTailPainter(),
            ),
          ),
        ),
        // Main warm rounded bubble card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 15, 18, 13),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFFFFFFFF),
                Color(0xFFFFFBF2),
              ],
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: const Color(0xFFFF4D6A),
              width: 2.2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFFF3355).withValues(alpha: 0.34),
                blurRadius: 18,
                spreadRadius: 1,
                offset: const Offset(0, 4),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.22),
                blurRadius: 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text.rich(
                TextSpan(
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    color: Color(0xFF111827),
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    height: 1.32,
                    letterSpacing: -0.2,
                  ),
                  children: [
                    TextSpan(text: step.messagePrefix),
                    TextSpan(
                      text: step.messageHighlight,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        color: Color(0xFFEF0028),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (step.messageSuffix.isNotEmpty)
                      TextSpan(text: step.messageSuffix),
                  ],
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Step progress indicator dots
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(step.totalSteps, (idx) {
                      final bool active = (idx + 1) == step.stepNumber;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        width: active ? 18 : 7,
                        height: 7,
                        margin: const EdgeInsets.only(right: 5),
                        decoration: BoxDecoration(
                          color: active
                              ? const Color(0xFFEF0028)
                              : const Color(0xFFE5E7EB),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      );
                    }),
                  ),
                  // Next / Got It action pill
                  GestureDetector(
                    onTap: onPrimaryAction,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6.5,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFF3355), Color(0xFFEF0028)],
                        ),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFEF0028).withValues(alpha: 0.35),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            step.primaryActionLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (step.stepNumber < step.totalSteps) ...[
                            const SizedBox(width: 3),
                            const Icon(
                              Icons.arrow_forward_rounded,
                              color: Colors.white,
                              size: 14,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SpeechTailPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final Path fillPath = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(size.width * 0.42, size.height * 0.78, size.width, size.height)
      ..quadraticBezierTo(size.width * 0.72, size.height * 0.36, size.width * 0.78, 0)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..color = const Color(0xFFFFFBF2)
        ..style = PaintingStyle.fill,
    );

    final Path borderPath = Path()
      ..moveTo(0, 1)
      ..quadraticBezierTo(size.width * 0.42, size.height * 0.78, size.width, size.height)
      ..quadraticBezierTo(size.width * 0.72, size.height * 0.36, size.width * 0.78, 1);

    canvas.drawPath(
      borderPath,
      Paint()
        ..color = const Color(0xFFFF4D6A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
