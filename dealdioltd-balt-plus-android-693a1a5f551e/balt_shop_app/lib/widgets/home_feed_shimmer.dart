import 'package:flutter/material.dart';

/// Shared sweeping diagonal gradient shimmer wrapper (zero external dependencies)
class _ShimmerSweep extends StatefulWidget {
  final Widget child;
  const _ShimmerSweep({required this.child});

  @override
  State<_ShimmerSweep> createState() => _ShimmerSweepState();
}

class _ShimmerSweepState extends State<_ShimmerSweep> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1350),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final slide = (_controller.value * 2.6) - 1.3;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: Alignment(-1.0 + slide, -0.35),
              end: Alignment(1.0 + slide, 0.35),
              colors: const [
                Color(0xFFE7EAF0),
                Color(0xFFF7F8FA),
                Color(0xFFE7EAF0),
              ],
              stops: const [0.15, 0.5, 0.85],
            ).createShader(bounds);
          },
          child: child,
        );
      },
    );
  }
}

class _ShimmerBox extends StatelessWidget {
  final double? width;
  final double? height;
  final double radius;
  final bool isCircle;

  const _ShimmerBox({
    this.width,
    this.height,
    this.radius = 8,
    this.isCircle = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFFE9ECF1),
        shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: isCircle ? null : BorderRadius.circular(radius),
      ),
    );
  }
}

/// Lightweight sweeping diagonal shimmer surface for media/video placeholders
/// (avoids ShaderMask saveLayer overhead inside scrolling SliverList items).
class FeedMediaShimmerBox extends StatefulWidget {
  final double? width;
  final double? height;
  final double borderRadius;

  const FeedMediaShimmerBox({
    super.key,
    this.width,
    this.height,
    this.borderRadius = 0,
  });

  @override
  State<FeedMediaShimmerBox> createState() => _FeedMediaShimmerBoxState();
}

class _FeedMediaShimmerBoxState extends State<FeedMediaShimmerBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1350),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final slide = (_controller.value * 2.6) - 1.3;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: widget.borderRadius > 0
                ? BorderRadius.circular(widget.borderRadius)
                : null,
            gradient: LinearGradient(
              begin: Alignment(-1.0 + slide, -0.35),
              end: Alignment(1.0 + slide, 0.35),
              colors: const [
                Color(0xFFE7EAF0),
                Color(0xFFF7F8FA),
                Color(0xFFE7EAF0),
              ],
              stops: const [0.15, 0.5, 0.85],
            ),
          ),
        );
      },
    );
  }
}

/// Horizontal story circles shimmer placeholder for the Home top followed-brands bar
class HomeStoriesShimmer extends StatelessWidget {
  const HomeStoriesShimmer({super.key});

  @override
  Widget build(BuildContext context) {
    return _ShimmerSweep(
      child: SizedBox(
        height: 110,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          itemCount: 5,
          separatorBuilder: (_, __) => const SizedBox(width: 14),
          itemBuilder: (_, __) => const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ShimmerBox(width: 68, height: 68, isCircle: true),
              SizedBox(height: 8),
              _ShimmerBox(width: 56, height: 10, radius: 5),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full-width Instagram-style feed card shimmer skeleton for Home initial load,
/// pull-to-refresh, and pagination loading states.
class HomeFeedCardShimmer extends StatelessWidget {
  final int count;
  const HomeFeedCardShimmer({super.key, this.count = 2});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.white,
      child: _ShimmerSweep(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: List.generate(count, (_) => _buildSingleCard(context)),
        ),
      ),
    );
  }

  Widget _buildSingleCard(BuildContext context) {
    final screenW = MediaQuery.of(context).size.width;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Card header: circular avatar + 2 text lines + right pill button
        const Padding(
          padding: EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: Row(
            children: [
              _ShimmerBox(width: 44, height: 44, isCircle: true),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ShimmerBox(width: 152, height: 12, radius: 6),
                    SizedBox(height: 8),
                    _ShimmerBox(width: 100, height: 10, radius: 5),
                  ],
                ),
              ),
              _ShimmerBox(width: 80, height: 28, radius: 14),
            ],
          ),
        ),

        // Full-width square/tall media box placeholder
        const AspectRatio(
          aspectRatio: 0.96,
          child: _ShimmerBox(width: double.infinity, radius: 0),
        ),

        // Action row: 2 left pills + wider right pill
        const Padding(
          padding: EdgeInsets.fromLTRB(14, 14, 14, 10),
          child: Row(
            children: [
              _ShimmerBox(width: 64, height: 15, radius: 7.5),
              SizedBox(width: 14),
              _ShimmerBox(width: 62, height: 15, radius: 7.5),
              Spacer(),
              _ShimmerBox(width: 104, height: 26, radius: 13),
            ],
          ),
        ),

        // Caption lines placeholder
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ShimmerBox(width: (screenW * 0.62).clamp(180.0, 260.0), height: 11, radius: 5.5),
              const SizedBox(height: 8),
              _ShimmerBox(width: (screenW * 0.42).clamp(120.0, 185.0), height: 10, radius: 5),
            ],
          ),
        ),

        const Divider(height: 6, thickness: 6, color: Color(0xFFF3F4F6)),
      ],
    );
  }
}
