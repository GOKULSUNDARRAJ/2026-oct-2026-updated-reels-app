import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// ScrollBehavior that suppresses overscroll stretch/glow indicators so short
/// tabs below a sticky tab bar never show rubber-band or blank overscroll space.
class NoOverscrollBehavior extends ScrollBehavior {
  const NoOverscrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}

/// Custom ScrollPhysics for tabs inside a NestedScrollView with a sticky TabBar.
///
/// - While the profile header / TabBar has not yet become sticky (or can scroll
///   back down), touch drags on the tab body are accepted so the header scrolls
///   naturally from anywhere on screen.
/// - Once the TabBar is sticky at the top:
///   * If [canInnerScroll] is true (actual content height > available viewport height),
///     normal ClampingScrollPhysics scrolling is enabled.
///   * If [canInnerScroll] is false (actual content height <= available viewport height),
///     further downward scrolling into blank space is strictly prevented.
class StickyAwareTabScrollPhysics extends ClampingScrollPhysics {
  final bool Function() canOuterScrollUp;
  final bool Function() canOuterScrollDown;
  final bool canInnerScroll;

  const StickyAwareTabScrollPhysics({
    required this.canOuterScrollUp,
    required this.canOuterScrollDown,
    required this.canInnerScroll,
    super.parent,
  });

  @override
  StickyAwareTabScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return StickyAwareTabScrollPhysics(
      canOuterScrollUp: canOuterScrollUp,
      canOuterScrollDown: canOuterScrollDown,
      canInnerScroll: canInnerScroll,
      parent: buildParent(ancestor),
    );
  }

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) {
    if (canInnerScroll) return true;
    if (canOuterScrollUp() || canOuterScrollDown()) return true;
    return position.pixels != 0.0 ||
        position.minScrollExtent != position.maxScrollExtent;
  }

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) {
    // Strictly block scrolling past 0.0 when content fits inside the sticky viewport
    if (!canInnerScroll && value > 0.0) {
      return value - position.pixels;
    }
    return super.applyBoundaryConditions(position, value);
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    // Prevent fling momentum from pushing past 0.0 on short tabs
    if (!canInnerScroll && position.pixels <= 0.0 && velocity > 0.0) {
      return null;
    }
    return super.createBallisticSimulation(position, velocity);
  }
}

/// Wraps a multi-sliver group (such as [SliverMainAxisGroup] containing a
/// pinned header, profile details, and a pinned TabBar) and reports the exact
/// combined pinned height as [SliverGeometry.maxScrollObstructionExtent].
///
/// Flutter's [RenderSliverMainAxisGroup] currently leaves
/// `maxScrollObstructionExtent` at `0.0`, which causes [SliverOverlapAbsorber]
/// to absorb `0px` and lets [NestedScrollView]'s outer scroll push tab content
/// upward underneath the pinned AppBar + TabBar. Wrapping the group in
/// [SliverPinnedExtentReporter] inside [SliverOverlapAbsorber] ensures the
/// outer scroll stops at the exact pixel the TabBar becomes sticky.
class SliverPinnedExtentReporter extends SingleChildRenderObjectWidget {
  final double pinnedExtent;

  const SliverPinnedExtentReporter({
    super.key,
    required this.pinnedExtent,
    required Widget sliver,
  }) : super(child: sliver);

  @override
  RenderSliverPinnedExtentReporter createRenderObject(BuildContext context) {
    return RenderSliverPinnedExtentReporter(pinnedExtent: pinnedExtent);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    RenderSliverPinnedExtentReporter renderObject,
  ) {
    renderObject.pinnedExtent = pinnedExtent;
  }
}

class RenderSliverPinnedExtentReporter extends RenderProxySliver {
  double _pinnedExtent;

  RenderSliverPinnedExtentReporter({required double pinnedExtent})
      : _pinnedExtent = pinnedExtent;

  double get pinnedExtent => _pinnedExtent;
  set pinnedExtent(double value) {
    if (_pinnedExtent == value) return;
    _pinnedExtent = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    if (child == null) {
      geometry = SliverGeometry.zero;
      return;
    }
    child!.layout(constraints, parentUsesSize: true);
    final SliverGeometry childGeometry = child!.geometry!;
    if (childGeometry.scrollOffsetCorrection != null) {
      geometry = childGeometry;
      return;
    }
    final double clampedObstruction =
        _pinnedExtent.clamp(0.0, childGeometry.scrollExtent);
    geometry = childGeometry.copyWith(
      maxScrollObstructionExtent: clampedObstruction,
    );
  }
}

/// Measures its child's actual laid-out [Size] without imposing fixed heights
/// and notifies [onChange] whenever layout dimensions change (e.g., dynamically
/// loaded content, text wrapping, or screen resize).
class MeasureSize extends SingleChildRenderObjectWidget {
  final ValueChanged<Size> onChange;

  const MeasureSize({
    super.key,
    required this.onChange,
    required super.child,
  });

  @override
  RenderMeasureSize createRenderObject(BuildContext context) {
    return RenderMeasureSize(onChange);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderMeasureSize renderObject,
  ) {
    renderObject.onChange = onChange;
  }
}

class RenderMeasureSize extends RenderProxyBox {
  ValueChanged<Size> onChange;
  Size? _lastSize;

  RenderMeasureSize(this.onChange);

  @override
  void performLayout() {
    super.performLayout();
    final newSize = child?.size;
    if (newSize == null || _lastSize == newSize) return;
    _lastSize = newSize;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      onChange(newSize);
    });
  }
}

/// Dynamically measures both the available viewport height below a sticky TabBar
/// and the actual laid-out height of [child]. Injects the absorbed pinned header
/// overlap via [SliverOverlapInjector] so tab content starts flush beneath the
/// sticky TabBar with zero sliding underneath it. Enables normal scrolling when
/// `contentHeight > availableViewportHeight` and prevents further scrolling (with
/// zero blank space) when `contentHeight <= availableViewportHeight`, while
/// keeping initial header scrolling natural via [NestedScrollView]'s
/// [PrimaryScrollController].
class DynamicStickyTabScrollView extends StatefulWidget {
  final Widget child;
  final ScrollController outerController;
  final SliverOverlapAbsorberHandle overlapHandle;
  final double pinnedTopHeight;
  final EdgeInsetsGeometry padding;
  final Color? backgroundColor;
  final Object? recalculationKey;
  final PageStorageKey<String>? storageKey;

  const DynamicStickyTabScrollView({
    super.key,
    required this.child,
    required this.outerController,
    required this.overlapHandle,
    required this.pinnedTopHeight,
    this.padding = EdgeInsets.zero,
    this.backgroundColor,
    this.recalculationKey,
    this.storageKey,
  });

  @override
  State<DynamicStickyTabScrollView> createState() =>
      _DynamicStickyTabScrollViewState();
}

class _DynamicStickyTabScrollViewState
    extends State<DynamicStickyTabScrollView> {
  double _measuredContentHeight = 0.0;
  double _lastOverlapExtent = 0.0;

  @override
  void initState() {
    super.initState();
    _lastOverlapExtent = widget.overlapHandle.layoutExtent ?? 0.0;
    widget.overlapHandle.addListener(_onOverlapChanged);
  }

  @override
  void didUpdateWidget(covariant DynamicStickyTabScrollView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.overlapHandle != widget.overlapHandle) {
      oldWidget.overlapHandle.removeListener(_onOverlapChanged);
      _lastOverlapExtent = widget.overlapHandle.layoutExtent ?? 0.0;
      widget.overlapHandle.addListener(_onOverlapChanged);
    }
  }

  @override
  void dispose() {
    widget.overlapHandle.removeListener(_onOverlapChanged);
    super.dispose();
  }

  void _onOverlapChanged() {
    if (!mounted) return;
    final double next = widget.overlapHandle.layoutExtent ?? 0.0;
    if ((next - _lastOverlapExtent).abs() > 0.5) {
      _lastOverlapExtent = next;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
  }

  bool _canOuterScrollUp() {
    if (!widget.outerController.hasClients) return true;
    final pos = widget.outerController.position;
    return pos.pixels < pos.maxScrollExtent - 0.5;
  }

  bool _canOuterScrollDown() {
    if (!widget.outerController.hasClients) return false;
    final pos = widget.outerController.position;
    return pos.pixels > pos.minScrollExtent + 0.5;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double totalViewportHeight =
            (constraints.maxHeight.isFinite && constraints.maxHeight > 0)
                ? constraints.maxHeight
                : MediaQuery.of(context).size.height;
        final double handleExtent = widget.overlapHandle.layoutExtent ?? 0.0;
        final double effectivePinnedExtent =
            handleExtent > 0.0 ? handleExtent : widget.pinnedTopHeight;
        final double availableViewportHeight =
            (totalViewportHeight - effectivePinnedExtent)
                .clamp(0.0, double.infinity);

        final bool canInnerScroll =
            _measuredContentHeight > (availableViewportHeight + 1.0);

        final ScrollPhysics physics = StickyAwareTabScrollPhysics(
          canOuterScrollUp: _canOuterScrollUp,
          canOuterScrollDown: _canOuterScrollDown,
          canInnerScroll: canInnerScroll,
        );

        Widget scrollView = CustomScrollView(
          key: widget.storageKey,
          // Keep controller: null so NestedScrollView attaches its PrimaryScrollController
          // and coordinates smooth header collapse + sticky transition seamlessly.
          physics: physics,
          slivers: [
            SliverOverlapInjector(handle: widget.overlapHandle),
            SliverToBoxAdapter(
              child: MeasureSize(
                onChange: (size) {
                  if (!mounted) return;
                  if ((size.height - _measuredContentHeight).abs() > 0.5) {
                    setState(() => _measuredContentHeight = size.height);
                  }
                },
                child: Padding(
                  padding: widget.padding,
                  child: widget.child,
                ),
              ),
            ),
          ],
        );

        if (!canInnerScroll) {
          scrollView = ScrollConfiguration(
            behavior: const NoOverscrollBehavior(),
            child: scrollView,
          );
        }

        if (widget.backgroundColor != null) {
          return ColoredBox(
            color: widget.backgroundColor!,
            child: scrollView,
          );
        }
        return scrollView;
      },
    );
  }
}
