import 'package:flutter/material.dart';
import '../home_screen.dart';
import '../widgets/reel_player.dart';
import '../widgets/reel_comments_bottom_sheet.dart';
import '../widgets/home_feed_utils.dart';
class ProfileReelsPlayerScreen extends StatefulWidget {
  final List<Map<String, dynamic>> reels;
  final int initialIndex;
  final VoidCallback? onReelDeleted;
  final bool autoOpenComments;

  const ProfileReelsPlayerScreen({
    Key? key,
    required this.reels,
    required this.initialIndex,
    this.onReelDeleted,
    this.autoOpenComments = false,
  }) : super(key: key);

  @override
  State<ProfileReelsPlayerScreen> createState() => _ProfileReelsPlayerScreenState();
}

class _ProfileReelsPlayerScreenState extends State<ProfileReelsPlayerScreen> {
  late PageController _pageController;
  late int _currentIndex;
  int _dragStartIndex = 0;
  double _currentDragDistance = 0.0;
  bool _hasDeletedReels = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _dragStartIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
    if (widget.autoOpenComments && widget.reels.isNotEmpty && widget.initialIndex < widget.reels.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          final targetReel = widget.reels[widget.initialIndex];
          final bool commentsDisabled = targetReel['comments_disabled'] == true ||
              targetReel['comments_disabled'] == 1 ||
              targetReel['comments_disabled'] == '1' ||
              targetReel['comments_disabled'] == 'true';
          if (!commentsDisabled) {
            showCommentsBottomSheet(context, targetReel);
          }
        }
      });
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        Navigator.pop(context, _hasDeletedReels);
        return false;
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white, size: 28),
            onPressed: () => Navigator.pop(context, _hasDeletedReels),
          ),
          title: Text(
            (widget.reels.isNotEmpty && _currentIndex < widget.reels.length && widget.reels[_currentIndex]['type'] == 'POST')
                ? 'Posts'
                : 'Reels',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.bold,
              shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
            ),
          ),
          actions: const [
            SizedBox(width: 48),
          ],
        ),
        extendBodyBehindAppBar: true,
        body: widget.reels.isEmpty
            ? const Center(
                child: Text(
                  'No reels available',
                  style: TextStyle(color: Colors.white70, fontSize: 16),
                ),
              )
            : NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (notification is ScrollStartNotification) {
                    _dragStartIndex = _currentIndex;
                    _currentDragDistance = 0.0;
                  } else if (notification is ScrollUpdateNotification) {
                    if (notification.dragDetails != null) {
                      _currentDragDistance += notification.dragDetails!.delta.dy.abs();
                    }
                  } else if (notification is ScrollEndNotification) {
                    if (_currentDragDistance > 45.0 &&
                        _dragStartIndex >= 0 &&
                        _dragStartIndex < widget.reels.length) {
                      final swipedItem = widget.reels[_dragStartIndex];
                      _currentDragDistance = 0.0;
                      SwipeTrackerService.recordCompletedSwipe(swipedItem);
                    }
                    _currentDragDistance = 0.0;
                  }
                  return false;
                },
                child: PageView.builder(
                  controller: _pageController,
                  physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                  scrollDirection: Axis.vertical,
                  itemCount: widget.reels.length,
                  onPageChanged: (index) {
                    setState(() {
                      _currentIndex = index;
                    });
                  },
                  itemBuilder: (context, index) {
                    final reelItem = widget.reels[index];
                    final reelId = reelItem['id']?.toString() ?? 'profile_reel_$index';
                    return ReelPlayer(
                    key: ValueKey('profile_reel_${reelId}_${checkIsFinalComposited(reelItem) ? 'final' : 'pending'}_${reelItem['videoUrl'] ?? ''}'),
                    reelData: reelItem,
                    isFocused: _currentIndex == index,
                    onDelete: () {
                      final delId = reelItem['id']?.toString().trim() ?? '';
                      if (delId.isNotEmpty) {
                        HomeScreen.globalDeletedPostNotifier.value = delId;
                      }
                      setState(() {
                        _hasDeletedReels = true;
                        if (reelItem['id'] != null) {
                          widget.reels.removeWhere((r) => r['id']?.toString() == reelItem['id']?.toString());
                        } else if (index < widget.reels.length) {
                          widget.reels.removeAt(index);
                        }
                        if (widget.onReelDeleted != null) {
                          widget.onReelDeleted!();
                        }
                        if (widget.reels.isEmpty) {
                          Navigator.pop(context, true);
                        } else {
                          if (_currentIndex >= widget.reels.length) {
                            _currentIndex = widget.reels.length - 1;
                          }
                        }
                      });
                    },
                  );
                  },
                ),
              ),
      ),
    );
  }
}
