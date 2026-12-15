import 'package:flutter/material.dart';

/// Shared sweeping gradient shimmer wrapper (zero external dependencies)
class _ShimmerSweep extends StatefulWidget {
  final Widget child;
  final List<Color> colors;
  const _ShimmerSweep({
    required this.child,
    this.colors = const [
      Color(0xFFECEEF2),
      Color(0xFFF8F9FB),
      Color(0xFFECEEF2),
    ],
  });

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
      duration: const Duration(milliseconds: 1250),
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
        final slide = (_controller.value * 2.4) - 1.2;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: Alignment(-1.0 + slide, -0.2),
              end: Alignment(1.0 + slide, 0.2),
              colors: widget.colors,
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
  final double height;
  final double radius;
  final bool isCircle;

  const _ShimmerBox({
    this.width,
    required this.height,
    this.radius = 8,
    this.isCircle = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFFE9EBEF),
        shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: isCircle ? null : BorderRadius.circular(radius),
      ),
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

/// Full-width Reels / Deal feed card shimmer skeleton for Home & inline My Deals loading states
class HomeFeedCardShimmer extends StatelessWidget {
  final int count;
  const HomeFeedCardShimmer({super.key, this.count = 2});

  @override
  Widget build(BuildContext context) {
    return _ShimmerSweep(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: List.generate(count, (i) => _buildSingleCard()),
      ),
    );
  }

  Widget _buildSingleCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Card header: circular avatar + store name/subtitle + right pill
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Row(
            children: [
              _ShimmerBox(width: 40, height: 40, isCircle: true),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ShimmerBox(width: 145, height: 13, radius: 6),
                    SizedBox(height: 6),
                    _ShimmerBox(width: 95, height: 10, radius: 5),
                  ],
                ),
              ),
              _ShimmerBox(width: 76, height: 28, radius: 14),
            ],
          ),
        ),

        // Large hero media card placeholder
        const _ShimmerBox(height: 295, radius: 0),

        // Action row placeholder (Like, Share, right pill)
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Row(
            children: [
              _ShimmerBox(width: 60, height: 16, radius: 8),
              SizedBox(width: 18),
              _ShimmerBox(width: 60, height: 16, radius: 8),
              Spacer(),
              _ShimmerBox(width: 96, height: 26, radius: 13),
            ],
          ),
        ),

        // Caption lines placeholder
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ShimmerBox(width: 220, height: 12, radius: 6),
              SizedBox(height: 7),
              _ShimmerBox(width: 150, height: 10, radius: 5),
            ],
          ),
        ),

        const Divider(height: 6, thickness: 6, color: Color(0xFFF3F4F6)),
      ],
    );
  }
}

/// Lightweight sweeping shimmer tile (no ShaderMask saveLayer overhead)
class DarkShimmerBox extends StatefulWidget {
  final double? width;
  final double? height;
  final double borderRadius;
  final bool isLight;

  const DarkShimmerBox({
    super.key,
    this.width,
    this.height,
    this.borderRadius = 0,
    this.isLight = false,
  });

  @override
  State<DarkShimmerBox> createState() => _DarkShimmerBoxState();
}

class _DarkShimmerBoxState extends State<DarkShimmerBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1250),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.isLight
        ? const [
            Color(0xFFECEEF2),
            Color(0xFFF8F9FB),
            Color(0xFFECEEF2),
          ]
        : const [
            Color(0xFF1A1A1E),
            Color(0xFF303038),
            Color(0xFF1A1A1E),
          ];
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
              begin: Alignment(-1.0 + slide, -0.25),
              end: Alignment(1.0 + slide, 0.25),
              colors: colors,
              stops: const [0.15, 0.5, 0.85],
            ),
          ),
        );
      },
    );
  }
}

/// 3-column shimmer grid skeleton for Saved Reels / Favourites while loading
class SavedReelsGridShimmer extends StatelessWidget {
  final int itemCount;
  final int crossAxisCount;
  final double spacing;
  final double childAspectRatio;
  final EdgeInsetsGeometry padding;
  final bool shrinkWrap;
  final bool isLight;

  const SavedReelsGridShimmer({
    super.key,
    this.itemCount = 18,
    this.crossAxisCount = 3,
    this.spacing = 3.0,
    this.childAspectRatio = 1.0,
    this.padding = const EdgeInsets.all(4.0),
    this.shrinkWrap = false,
    this.isLight = false,
  });

  @override
  Widget build(BuildContext context) {
    final baseColor = isLight ? const Color(0xFFECEEF2) : const Color(0xFF1A1A1E);
    final colors = isLight
        ? const [
            Color(0xFFECEEF2),
            Color(0xFFF8F9FB),
            Color(0xFFECEEF2),
          ]
        : const [
            Color(0xFF1A1A1E),
            Color(0xFF303038),
            Color(0xFF1A1A1E),
          ];
    return _ShimmerSweep(
      colors: colors,
      child: GridView.builder(
        shrinkWrap: shrinkWrap,
        physics: const NeverScrollableScrollPhysics(),
        padding: padding,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          crossAxisSpacing: spacing,
          mainAxisSpacing: spacing,
          childAspectRatio: childAspectRatio,
        ),
        itemCount: itemCount,
        itemBuilder: (_, __) => DecoratedBox(
          decoration: BoxDecoration(color: baseColor),
        ),
      ),
    );
  }
}
