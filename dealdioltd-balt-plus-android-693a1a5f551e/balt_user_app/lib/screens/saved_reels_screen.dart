import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'profile_reels_player_screen.dart';
import '../services/saved_reels_service.dart';
import '../widgets/home_feed_shimmer.dart';
import '../widgets/home_feed_utils.dart';
import '../widgets/home_feed_widgets.dart';
import '../theme/app_theme.dart';
import '../theme/responsive_layout.dart';

class SavedReelsScreen extends StatefulWidget {
  const SavedReelsScreen({Key? key}) : super(key: key);

  @override
  State<SavedReelsScreen> createState() => _SavedReelsScreenState();
}

class _SavedReelsScreenState extends State<SavedReelsScreen> {
  List<Map<String, dynamic>> _savedReels = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    SavedReelsService.versionNotifier.addListener(_onSavedReelsChanged);
    final cached = SavedReelsService.cachedReels;
    if (cached.isNotEmpty) {
      _savedReels = List<Map<String, dynamic>>.from(cached);
      _isLoading = false;
    }
    _loadSavedReels(showSkeleton: cached.isEmpty);
  }

  @override
  void dispose() {
    SavedReelsService.versionNotifier.removeListener(_onSavedReelsChanged);
    super.dispose();
  }

  void _onSavedReelsChanged() {
    if (!mounted) return;
    setState(() {
      _savedReels = List<Map<String, dynamic>>.from(SavedReelsService.cachedReels);
    });
  }

  Future<void> _loadSavedReels({bool showSkeleton = false}) async {
    if (showSkeleton && mounted && !_isLoading) {
      setState(() => _isLoading = true);
    }
    try {
      final synced = await SavedReelsService.fetchSavedReels(forceRefresh: true);
      if (mounted) {
        setState(() {
          _savedReels = List<Map<String, dynamic>>.from(synced);
          _isLoading = false;
        });
        return;
      }
    } catch (e) {
      debugPrint('Load saved reels error: $e');
    }
    if (mounted) {
      setState(() {
        _savedReels = List<Map<String, dynamic>>.from(SavedReelsService.cachedReels);
        _isLoading = false;
      });
    }
  }

  Widget _buildTileThumbnail(Map<String, dynamic> item, String rawVideoUrl) {
    final rawImageUrl = resolveImagePath(item);
    final cleanImg = rawImageUrl.startsWith('file://')
        ? rawImageUrl.replaceFirst('file://', '')
        : rawImageUrl;
    final bool isHttpImg = cleanImg.startsWith('http') &&
        (!isGenericMediaUrl(cleanImg) || rawVideoUrl.isEmpty);
    final bool isLocalImg =
        cleanImg.isNotEmpty && !cleanImg.startsWith('http') && File(cleanImg).existsSync();

    if (isHttpImg) {
      return CachedNetworkImage(
        imageUrl: cleanImg,
        fit: BoxFit.cover,
        fadeInDuration: const Duration(milliseconds: 180),
        placeholder: (_, __) => const DarkShimmerBox(isLight: true),
        errorWidget: (_, __, ___) {
          if (rawVideoUrl.isNotEmpty) {
            return VideoThumbnailTile(
              key: ValueKey('saved_vid_err_$rawVideoUrl'),
              videoUrl: rawVideoUrl,
              fallbackImageUrl: null,
              isLight: true,
            );
          }
          return const ProfileThumbnailPlaceholder(isLight: true);
        },
      );
    }

    if (isLocalImg) {
      return Image.file(
        File(cleanImg),
        fit: BoxFit.cover,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || frame != null) return child;
          return const DarkShimmerBox(isLight: true);
        },
        errorBuilder: (_, __, ___) {
          if (rawVideoUrl.isNotEmpty) {
            return VideoThumbnailTile(
              key: ValueKey('saved_vid_locerr_$rawVideoUrl'),
              videoUrl: rawVideoUrl,
              fallbackImageUrl: null,
              isLight: true,
            );
          }
          return const ProfileThumbnailPlaceholder(isLight: true);
        },
      );
    }

    if (rawVideoUrl.isNotEmpty) {
      return VideoThumbnailTile(
        key: ValueKey('saved_vid_$rawVideoUrl'),
        videoUrl: rawVideoUrl,
        fallbackImageUrl: cleanImg.startsWith('http') && !isGenericMediaUrl(cleanImg)
            ? cleanImg
            : null,
        isLight: true,
      );
    }

    return const ProfileThumbnailPlaceholder(isLight: true);
  }

  @override
  Widget build(BuildContext context) {
    final HnfAppColors hnf = HnfAppColors.of(context);
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: hnf.surface,
      appBar: AppBar(
        backgroundColor: hnf.surface,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle:
            isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        elevation: 0,
        title: Text(
          'Saved Reels',
          style: TextStyle(
            fontFamily: kAppFontFamily,
            color: hnf.ink,
            fontWeight: FontWeight.w700,
          ),
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: hnf.ink),
          onPressed: () => Navigator.pop(context),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: hnf.border),
        ),
      ),
      body: _isLoading
          ? SavedReelsGridShimmer(isLight: !isDark)
          : RefreshIndicator(
              color: hnf.primary,
              backgroundColor: hnf.surfaceCard,
              onRefresh: () => _loadSavedReels(showSkeleton: false),
              child: _savedReels.isEmpty
                  ? LayoutBuilder(
                      builder: (context, constraints) => SingleChildScrollView(
                        physics: ResponsiveLayout.scrollPhysics(
                          context,
                          alwaysScrollable: true,
                        ),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: constraints.maxHeight),
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 24),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(20),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: hnf.surfaceMuted,
                                    ),
                                    child: Icon(Icons.bookmark_border, color: hnf.inkMuted, size: 56),
                                  ),
                                  const SizedBox(height: 18),
                                  Text(
                                    'No saved reels yet',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: kAppFontFamily,
                                      color: hnf.ink,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Save reels by tapping the bookmark icon while watching!',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: kAppFontFamily,
                                      color: hnf.inkMuted,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w400,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    )
                  : GridView.builder(
                      physics: ResponsiveLayout.scrollPhysics(
                        context,
                        alwaysScrollable: true,
                      ),
                      padding: const EdgeInsets.all(4.0),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: ResponsiveLayout.gridColumns(
                          context,
                          phone: 3,
                          tablet: 4,
                          largeTablet: 6,
                        ),
                        crossAxisSpacing: 3.0,
                        mainAxisSpacing: 3.0,
                        childAspectRatio: 1.0,
                      ),
                      itemCount: _savedReels.length,
                      itemBuilder: (context, index) {
                        final item = _savedReels[index];
                        final itemKey =
                            (item['id'] ?? item['serverId'] ?? item['feedItemId'] ?? index)
                                .toString();
                        final rawVideoUrl = (item['videoUrl'] ??
                                item['dealVideo'] ??
                                item['mediaUrl'] ??
                                item['localVideoPath'] ??
                                '')
                            .toString()
                            .trim();
                        final videoLower = rawVideoUrl.toLowerCase().split('?').first;
                        final bool hasVideo = (item['type']?.toString().toUpperCase() == 'REEL' ||
                                rawVideoUrl.isNotEmpty) &&
                            !videoLower.endsWith('.jpg') &&
                            !videoLower.endsWith('.jpeg') &&
                            !videoLower.endsWith('.png') &&
                            !videoLower.endsWith('.webp');

                        return GestureDetector(
                          key: ValueKey('saved_tile_$itemKey'),
                          onTap: () async {
                            final navigator = Navigator.of(context);
                            final dynamic navResult = await navigator.push(
                              MaterialPageRoute(
                                builder: (_) => ProfileReelsPlayerScreen(
                                  reels: List<Map<String, dynamic>>.from(_savedReels),
                                  initialIndex: index,
                                ),
                              ),
                            );
                            if (navResult is int && mounted) {
                              navigator.pop(navResult);
                            } else if (mounted) {
                              await _loadSavedReels(showSkeleton: false);
                            }
                          },
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              _buildTileThumbnail(item, hasVideo ? rawVideoUrl : ''),
                              if (hasVideo)
                                const Positioned(
                                  top: 6,
                                  right: 6,
                                  child: Icon(
                                    Icons.play_arrow,
                                    color: Colors.white,
                                    size: 20,
                                    shadows: [
                                      Shadow(color: Colors.black87, blurRadius: 4),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}
