import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class RotatingLocationTimeSubtitle extends StatefulWidget {
  final String location;
  final dynamic createdAt;
  final TextStyle? style;
  final bool isDarkTheme;
  final int maxLocationChars;

  const RotatingLocationTimeSubtitle({
    Key? key,
    required this.location,
    this.createdAt,
    this.style,
    this.isDarkTheme = false,
    this.maxLocationChars = 26,
  }) : super(key: key);

  @override
  State<RotatingLocationTimeSubtitle> createState() => _RotatingLocationTimeSubtitleState();
}

class _RotatingLocationTimeSubtitleState extends State<RotatingLocationTimeSubtitle> {
  Timer? _timer;
  bool _showLocation = true;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant RotatingLocationTimeSubtitle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.location != widget.location || oldWidget.createdAt != widget.createdAt) {
      _startTimer();
    }
  }

  void _startTimer() {
    _timer?.cancel();
    final timeStr = _formatRelativeTime(widget.createdAt);
    final hasLoc = widget.location.trim().isNotEmpty;
    final hasTime = timeStr.trim().isNotEmpty;

    // Only alternate if both location and time are available
    if (hasLoc && hasTime) {
      _timer = Timer.periodic(const Duration(seconds: 3), (timer) {
        if (mounted) {
          setState(() {
            _showLocation = !_showLocation;
          });
        }
      });
    } else {
      _showLocation = hasLoc;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _truncateLocation(String raw) {
    final clean = raw.trim();
    if (clean.length <= widget.maxLocationChars) return clean;
    return '${clean.substring(0, widget.maxLocationChars).trimRight()}...';
  }

  String _formatRelativeTime(dynamic rawDate) {
    if (rawDate == null) return '';
    DateTime? dt;
    if (rawDate is DateTime) {
      dt = rawDate;
    } else if (rawDate is int) {
      dt = DateTime.fromMillisecondsSinceEpoch(rawDate);
    } else if (rawDate is String && rawDate.trim().isNotEmpty) {
      dt = DateTime.tryParse(rawDate.trim());
      if (dt == null) {
        final ms = int.tryParse(rawDate.trim());
        if (ms != null) {
          dt = DateTime.fromMillisecondsSinceEpoch(ms);
        }
      }
    }
    if (dt == null) return '';

    final now = DateTime.now();
    final diff = now.difference(dt);

    if (diff.inSeconds < 60) {
      return 'Just now';
    } else if (diff.inMinutes < 60) {
      final mins = diff.inMinutes;
      return '$mins ${mins == 1 ? "min" : "mins"} ago';
    } else if (diff.inHours < 24) {
      final hours = diff.inHours;
      return '$hours ${hours == 1 ? "hour" : "hours"} ago';
    } else if (diff.inDays < 7) {
      final days = diff.inDays;
      return '$days ${days == 1 ? "day" : "days"} ago';
    } else if (diff.inDays < 30) {
      final weeks = (diff.inDays / 7).floor();
      return '$weeks ${weeks == 1 ? "week" : "weeks"} ago';
    } else if (diff.inDays < 365) {
      final months = (diff.inDays / 30).floor();
      return '$months ${months == 1 ? "month" : "month"} ago';
    } else {
      final years = (diff.inDays / 365).floor();
      return '$years ${years == 1 ? "year" : "years"} ago';
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasLoc = widget.location.trim().isNotEmpty;
    final timeStr = _formatRelativeTime(widget.createdAt);
    final hasTime = timeStr.trim().isNotEmpty;

    if (!hasLoc && !hasTime) return const SizedBox.shrink();

    final defaultStyle = TextStyle(
      color: widget.isDarkTheme ? Colors.white70 : Colors.black54,
      fontSize: 12,
      fontWeight: FontWeight.w500,
      shadows: widget.isDarkTheme ? const [Shadow(color: Colors.black87, blurRadius: 4)] : null,
    );

    final displayLoc = _truncateLocation(widget.location);
    final currentText = (_showLocation && hasLoc)
        ? displayLoc
        : (hasTime ? timeStr : displayLoc);

    final currentKey = (_showLocation && hasLoc) ? 'loc_$displayLoc' : 'time_$timeStr';

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      layoutBuilder: (Widget? currentChild, List<Widget> previousChildren) {
        return Stack(
          alignment: Alignment.centerLeft,
          children: <Widget>[
            ...previousChildren,
            if (currentChild != null) currentChild,
          ],
        );
      },
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: child,
        );
      },
      child: Text(
        currentText,
        key: ValueKey<String>(currentKey),
        style: widget.style ?? defaultStyle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
