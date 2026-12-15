import 'dart:convert';
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'profile_reels_player_screen.dart';
import '../widgets/home_feed_shimmer.dart';
import '../widgets/home_feed_utils.dart';
import '../widgets/home_feed_widgets.dart';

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
    _loadSavedReels(showSkeleton: true);
  }

  Future<void> _loadSavedReels({bool showSkeleton = false}) async {
    if (showSkeleton && mounted && !_isLoading) {
      setState(() => _isLoading = true);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedJson = prefs.getString('saved_reels_json');
      if (savedJson != null && savedJson.isNotEmpty) {
        final dynamic decoded = jsonDecode(savedJson);
        if (decoded is List) {
          final parsed = decoded
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          if (mounted) {
            setState(() {
              _savedReels = parsed;
              _isLoading = false;
            });
            return;
          }
        }
      }
    } catch (e) {
      debugPrint('Load saved reels error: $e');
    }
    if (mounted) {
      setState(() {
        _savedReels = [];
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
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        elevation: 0,
        title: const Text(
          'Saved Reels',
          style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: const Color(0xFFE5E7EB)),
        ),
      ),
      body: _isLoading
          ? const SavedReelsGridShimmer(isLight: true)
          : RefreshIndicator(
              color: const Color(0xFFEF0028),
              backgroundColor: Colors.white,
              onRefresh: () => _loadSavedReels(showSkeleton: false),
              child: _savedReels.isEmpty
                  ? LayoutBuilder(
                      builder: (context, constraints) => SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        child: SizedBox(
                          height: constraints.maxHeight,
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 24),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(20),
                                    decoration: const BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Color(0xFFF3F4F6),
                                    ),
                                    child: const Icon(Icons.bookmark_border, color: Colors.black38, size: 56),
                                  ),
                                  const SizedBox(height: 18),
                                  const Text(
                                    'No saved reels yet',
                                    style: TextStyle(
                                      color: Colors.black87,
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'Save reels by tapping the bookmark icon while watching!',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: Colors.black54, fontSize: 13),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    )
                  : GridView.builder(
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      padding: const EdgeInsets.all(4.0),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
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
