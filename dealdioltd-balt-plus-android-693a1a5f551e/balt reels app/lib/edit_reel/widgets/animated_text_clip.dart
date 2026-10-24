import 'dart:async';
import 'package:flutter/material.dart';
import '../models/edit_reel_models.dart';
import '../helpers/text_style_helpers.dart';

class StyledTextEditingController extends TextEditingController {
  List<StyledTextRange> styledRanges = [];
  TextStyle baseStyle = const TextStyle();
  String baseFontFamily = 'Modern';
  String globalEffect = 'None';

  StyledTextEditingController({String? text}) : super(text: text);

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final TextStyle effectiveStyle = style ?? baseStyle;
    if (styledRanges.isEmpty) {
      return TextSpan(text: text, style: effectiveStyle);
    }
    return buildRichTextSpan(
      text: text,
      baseStyle: effectiveStyle,
      styledRanges: styledRanges,
      baseFontFamily: baseFontFamily,
      globalEffect: globalEffect,
    );
  }
}

class LiveTextAnimationPreview extends StatefulWidget {
  final Widget child;
  final String animation;

  const LiveTextAnimationPreview({
    Key? key,
    required this.child,
    required this.animation,
  }) : super(key: key);

  @override
  State<LiveTextAnimationPreview> createState() => _LiveTextAnimationPreviewState();
}

class _LiveTextAnimationPreviewState extends State<LiveTextAnimationPreview> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _updateAnimation();
  }

  @override
  void didUpdateWidget(LiveTextAnimationPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      _updateAnimation();
    }
  }

  void _updateAnimation() {
    _controller.stop();
    _controller.reset();
    final anim = widget.animation;
    if (anim == 'Pop') {
      _controller.duration = const Duration(milliseconds: 800);
      _controller.repeat(reverse: true);
    } else if (anim == 'Jump') {
      _controller.duration = const Duration(milliseconds: 600);
      _controller.repeat(reverse: true);
    } else if (anim == 'Fade') {
      _controller.duration = const Duration(milliseconds: 1200);
      _controller.repeat(reverse: true);
    } else if (anim == 'Zoom') {
      _controller.duration = const Duration(milliseconds: 2500);
      _controller.repeat(reverse: true);
    } else if (anim == 'Slide') {
      _controller.duration = const Duration(milliseconds: 2000);
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final anim = widget.animation;
    if (anim == 'Pop') {
      final scaleAnim = Tween<double>(begin: 1.0, end: 1.15).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOutBack),
      );
      return ScaleTransition(scale: scaleAnim, child: widget.child);
    }
    if (anim == 'Jump') {
      final offsetAnim = Tween<Offset>(
        begin: Offset.zero,
        end: const Offset(0.0, -0.20),
      ).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      );
      return SlideTransition(position: offsetAnim, child: widget.child);
    }
    if (anim == 'Fade') {
      final opacityAnim = Tween<double>(begin: 0.35, end: 1.0).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      );
      return FadeTransition(opacity: opacityAnim, child: widget.child);
    }
    if (anim == 'Zoom') {
      final scaleAnim = Tween<double>(begin: 0.85, end: 1.20).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      );
      return ScaleTransition(scale: scaleAnim, child: widget.child);
    }
    if (anim == 'Slide') {
      final offsetAnim = Tween<Offset>(
        begin: const Offset(-0.15, 0.0),
        end: const Offset(0.15, 0.0),
      ).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      );
      return SlideTransition(position: offsetAnim, child: widget.child);
    }

    return widget.child;
  }
}

class AnimatedTextClip extends StatefulWidget {
  final String text;
  final String animation;
  final TextStyle style;
  final TextAlign textAlign;
  final List<StyledTextRange>? styledRanges;
  final String? globalEffect;

  const AnimatedTextClip({
    Key? key,
    required this.text,
    required this.animation,
    required this.style,
    required this.textAlign,
    this.styledRanges,
    this.globalEffect,
  }) : super(key: key);

  @override
  State<AnimatedTextClip> createState() => _AnimatedTextClipState();
}

class _AnimatedTextClipState extends State<AnimatedTextClip> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  int _charCount = 0;
  int _wordCount = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _startAnimation();
  }

  @override
  void didUpdateWidget(AnimatedTextClip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation || oldWidget.text != widget.text) {
      _startAnimation();
    }
  }

  void _startAnimation() {
    _timer?.cancel();
    _controller.stop();
    _controller.reset();

    final anim = widget.animation;
    if (anim == 'Typewriter') {
      _charCount = 0;
      _timer = Timer.periodic(const Duration(milliseconds: 150), (timer) {
        if (!mounted) return;
        setState(() {
          if (_charCount < widget.text.length) {
            _charCount++;
          } else {
            _charCount = 0;
          }
        });
      });
    } else if (anim == 'Step By Step') {
      _wordCount = 0;
      final words = widget.text.split(' ');
      _timer = Timer.periodic(const Duration(milliseconds: 400), (timer) {
        if (!mounted) return;
        setState(() {
          if (_wordCount < words.length) {
            _wordCount++;
          } else {
            _wordCount = 0;
          }
        });
      });
    } else if (anim == 'Pop') {
      _controller.duration = const Duration(milliseconds: 800);
      _controller.repeat(reverse: true);
    } else if (anim == 'Jump') {
      _controller.duration = const Duration(milliseconds: 600);
      _controller.repeat(reverse: true);
    } else if (anim == 'Fade') {
      _controller.duration = const Duration(milliseconds: 1200);
      _controller.repeat(reverse: true);
    } else if (anim == 'Zoom') {
      _controller.duration = const Duration(milliseconds: 2500);
      _controller.repeat(reverse: true);
    } else if (anim == 'Slide') {
      _controller.duration = const Duration(milliseconds: 2000);
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Widget _buildContent(String visibleText) {
    if (widget.styledRanges != null && widget.styledRanges!.isNotEmpty) {
      return RichText(
        textAlign: widget.textAlign,
        softWrap: true,
        text: buildRichTextSpan(
          text: visibleText,
          baseStyle: widget.style,
          styledRanges: widget.styledRanges!,
          globalEffect: widget.globalEffect ?? 'None',
        ),
      );
    }
    return Text(
      visibleText,
      style: widget.style,
      textAlign: widget.textAlign,
      softWrap: true,
      maxLines: null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final anim = widget.animation;

    if (anim == 'Typewriter') {
      final visibleText = widget.text.substring(0, _charCount.clamp(0, widget.text.length));
      return _buildContent(visibleText);
    }

    if (anim == 'Step By Step') {
      final words = widget.text.split(' ');
      final visibleWords = words.take(_wordCount.clamp(0, words.length)).join(' ');
      return _buildContent(visibleWords);
    }

    if (anim == 'Pop') {
      final scaleAnimation = Tween<double>(begin: 1.0, end: 1.15).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOutBack),
      );
      return ScaleTransition(
        scale: scaleAnimation,
        child: _buildContent(widget.text),
      );
    }

    if (anim == 'Jump') {
      final offsetAnimation = Tween<Offset>(
        begin: Offset.zero,
        end: const Offset(0.0, -0.25),
      ).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      );
      return SlideTransition(
        position: offsetAnimation,
        child: _buildContent(widget.text),
      );
    }

    if (anim == 'Fade') {
      final opacityAnimation = Tween<double>(begin: 0.25, end: 1.0).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      );
      return FadeTransition(
        opacity: opacityAnimation,
        child: _buildContent(widget.text),
      );
    }

    if (anim == 'Zoom') {
      final scaleAnimation = Tween<double>(begin: 0.85, end: 1.25).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      );
      return ScaleTransition(
        scale: scaleAnimation,
        child: _buildContent(widget.text),
      );
    }

    if (anim == 'Slide') {
      final offsetAnimation = Tween<Offset>(
        begin: const Offset(-0.15, 0.0),
        end: const Offset(0.15, 0.0),
      ).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      );
      return SlideTransition(
        position: offsetAnimation,
        child: _buildContent(widget.text),
      );
    }

    return _buildContent(widget.text);
  }
}
