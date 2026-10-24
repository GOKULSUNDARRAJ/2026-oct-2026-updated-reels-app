import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../home_screen.dart';
import '../new_media_screen.dart';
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
  bool _isAddPageOpen = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _dragStartIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
    if (widget.autoOpenComments && widget.reels.isNotEmpty && widget.initialIndex < widget.reels.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          showCommentsBottomSheet(context, widget.reels[widget.initialIndex]);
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
                    isFocused: !_isAddPageOpen && _currentIndex == index,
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
        bottomNavigationBar: _buildPlayerBottomNav(),
      ),
    );
  }

  Widget _buildPlayerBottomNav() {
    const Color activeColor = Colors.white;
    const Color inactiveColor = Colors.white54;
    const Color barBg = Colors.black;

    return Container(
      color: barBg,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: SafeArea(
        top: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildPlayerNavItem(0, Icons.home, Icons.home_outlined, activeColor, inactiveColor),
            _buildPlayerNavItem(
              1,
              Icons.play_circle_filled,
              Icons.play_circle_outline,
              activeColor,
              inactiveColor,
              customIconBuilder: (color) => ReelTabIcon(color: color, size: 26),
            ),
            _buildPlayerCreateButton(),
            _buildPlayerNavItem(3, Icons.chat_bubble, Icons.chat_bubble_outline, activeColor, inactiveColor, svgAsset: 'assets/icons/chat.svg'),
            _buildPlayerNavItem(4, Icons.person, Icons.person_outline, activeColor, inactiveColor),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayerNavItem(int index, IconData selectedIcon, IconData outlineIcon, Color activeCol, Color inactiveCol, {String? svgAsset, Widget Function(Color color)? customIconBuilder}) {
    final bool isActive = index == 1; // Play (Reels) tab is active
    final Color color = isActive ? activeCol : inactiveCol;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (index == 1) return; // Already on Reels tab
          Navigator.pop(context, index);
        },
        child: Container(
          height: 48,
          alignment: Alignment.center,
          child: customIconBuilder != null
              ? customIconBuilder(color)
              : svgAsset != null
                  ? SvgPicture.asset(
                      svgAsset,
                      width: 26,
                      height: 26,
                      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
                    )
                  : Icon(
                      isActive ? selectedIcon : outlineIcon,
                      color: color,
                      size: 28,
                    ),
        ),
      ),
    );
  }

  Widget _buildPlayerCreateButton() {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () async {
          setState(() {
            _isAddPageOpen = true;
          });
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const NewMediaScreen()),
          );
          if (mounted) {
            setState(() {
              _isAddPageOpen = false;
            });
          }
        },
        child: Container(
          height: 48,
          alignment: Alignment.center,
          child: Container(
            width: 48,
            height: 32,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Center(
              child: Icon(
                Icons.add,
                color: Colors.black,
                size: 22,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
