import 'package:flutter/material.dart';
import '../../widgets/home_feed_utils.dart';
import '../../widgets/reel_player.dart';
import '../../home_screen.dart';

class ReelsTab extends StatefulWidget {
  final List<Map<String, dynamic>> reels;
  final bool isLoading;
  final String userRole;
  final PageController pageController;
  final int focusedIndex;
  final bool isTabActive;
  final bool isAddPageOpen;
  final Future<void> Function() onRefresh;
  final ValueChanged<int> onPageChanged;
  final void Function(Map<String, dynamic> reel) onDelete;
  final VoidCallback onBackPress;

  const ReelsTab({
    super.key,
    required this.reels,
    required this.isLoading,
    required this.userRole,
    required this.pageController,
    required this.focusedIndex,
    required this.isTabActive,
    required this.isAddPageOpen,
    required this.onRefresh,
    required this.onPageChanged,
    required this.onDelete,
    required this.onBackPress,
  });

  @override
  State<ReelsTab> createState() => _ReelsTabState();
}

class _ReelsTabState extends State<ReelsTab> {
  int _dragStartIndex = 0;
  double _currentDragDistance = 0.0;

  @override
  Widget build(BuildContext context) {
    final reels = widget.reels;
    final isLoading = widget.isLoading;
    final userRole = widget.userRole;
    final pageController = widget.pageController;
    final focusedIndex = widget.focusedIndex;
    final isTabActive = widget.isTabActive;
    final isAddPageOpen = widget.isAddPageOpen;
    final onRefresh = widget.onRefresh;
    final onPageChanged = widget.onPageChanged;
    final onDelete = widget.onDelete;

    return Stack(
      children: [
        // Vertical PageView of Reels
        (isLoading && reels.isEmpty)
            ? Container(
                color: Colors.black,
                alignment: Alignment.center,
                child: const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                ),
              )
            : reels.isEmpty
                ? Container(
                    color: Colors.black,
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.movie_creation_outlined, size: 64, color: Colors.grey[800]),
                        const SizedBox(height: 16),
                        Text(
                          userRole == 'shopowner' ? 'No Reels Posted Yet' : 'No Reels available.',
                          style: const TextStyle(color: Colors.white70, fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          userRole == 'shopowner'
                              ? 'Tap + to record and share your first reel!'
                              : 'Tap + to record and share a new reel!',
                          style: const TextStyle(color: Colors.white38, fontSize: 13),
                        ),
                      ],
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: onRefresh,
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (notification) {
                        if (notification is ScrollStartNotification) {
                          _dragStartIndex = focusedIndex;
                          _currentDragDistance = 0.0;
                        } else if (notification is ScrollUpdateNotification) {
                          if (notification.dragDetails != null) {
                            _currentDragDistance += notification.dragDetails!.delta.dy.abs();
                          }
                        } else if (notification is ScrollEndNotification) {
                          if (_currentDragDistance > 45.0 &&
                              _dragStartIndex >= 0 &&
                              _dragStartIndex < reels.length) {
                            final swipedReel = reels[_dragStartIndex];
                            _currentDragDistance = 0.0;
                            SwipeTrackerService.recordCompletedSwipe(swipedReel);
                          }
                          _currentDragDistance = 0.0;
                        }
                        return false;
                      },
                      child: PageView.builder(
                        controller: pageController,
                        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                        scrollDirection: Axis.vertical,
                        itemCount: reels.length,
                        onPageChanged: onPageChanged,
                        itemBuilder: (context, index) {
                          final reelItem = reels[index];
                          final reelId = reelItem['id']?.toString() ?? 'main_reel_$index';
                          return ReelPlayer(
                            key: ValueKey('reel_${reelId}_${checkIsFinalComposited(reelItem) ? 'final' : 'pending'}_${reelItem['videoUrl'] ?? ''}'),
                            reelData: reelItem,
                            isFocused: !isAddPageOpen && isTabActive && focusedIndex == index,
                            onDelete: () => onDelete(reelItem),
                          );
                        },
                      ),
                    ),
                  ),

        // Top Header Overlay Bar (Back Arrow, Reels Title)
        SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 4.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white, size: 28),
                    onPressed: widget.onBackPress,
                  ),
                  const Text(
                    'Reels',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
