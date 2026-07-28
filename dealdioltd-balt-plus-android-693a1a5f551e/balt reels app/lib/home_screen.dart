import 'dart:io';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:audioplayers/audioplayers.dart';
import 'new_media_screen.dart';


class HomeScreen extends StatefulWidget {
  static final ValueNotifier<Map<String, dynamic>?> newPostNotifier = ValueNotifier(null);

  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _isLoadingApi = false;
  int _focusedReelIndex = 0;
  int _activeNavIndex = 0;
  late PageController _feedPageController;

  final List<Map<String, dynamic>> _reelsData = [
    {
      'type': 'REEL',
      'videoUrl': 'https://vjs.zencdn.net/v/oceans.mp4',
      'imageUrl': 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_200/product/8e84d22af5a169fc.png',
      'username': 'balt.creative',
      'caption': 'Discovering standard aesthetics in Balt Reels. The colors of nature are unmatched 🌸 #balt #reels',
      'musicName': 'Original Sound - balt.creative',
      'likes': '12.4K',
      'comments': '1.2K',
      'shares': '320',
      'isLiked': false,
    },
    {
      'type': 'POST',
      'videoUrl': null,
      'imageUrl': 'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?w=800',
      'username': 'Free Coffee',
      'caption': 'Free Coffee - Exclusive Deal (13.93mi away) #balt #coffee',
      'musicName': 'Original Sound - Balt Rewards',
      'likes': '1.8K',
      'comments': '140',
      'shares': '85',
      'isLiked': true,
    },
    {
      'type': 'REEL',
      'videoUrl': 'https://media.w3.org/2010/05/sintel/trailer_hd.mp4',
      'imageUrl': 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_200/product/8e84d22af5a169fc.png',
      'username': 'gokul_developer',
      'caption': 'Coding the new Reels app for Balt Development. Built with absolute speed & fluidity! 💻🔥 #flutter #dev',
      'musicName': 'Developer Lo-Fi Mix - CodingBeats',
      'likes': '32.1K',
      'comments': '3.4K',
      'shares': '1.8K',
      'isLiked': true,
    },
  ];

  @override
  void initState() {
    super.initState();
    _feedPageController = PageController();
    HomeScreen.newPostNotifier.addListener(_handleNewPost);
    _fetchFeedFromApi();
  }

  @override
  void dispose() {
    HomeScreen.newPostNotifier.removeListener(_handleNewPost);
    _feedPageController.dispose();
    super.dispose();
  }

  void _handleNewPost() {
    final newPost = HomeScreen.newPostNotifier.value;
    if (newPost != null) {
      setState(() {
        _reelsData.insert(0, newPost);
        _focusedReelIndex = 0;
      });
      if (_feedPageController.hasClients) {
        _feedPageController.animateToPage(
          0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
      HomeScreen.newPostNotifier.value = null;
    }
  }

  Future<void> _fetchFeedFromApi() async {
    setState(() {
      _isLoadingApi = true;
    });

    try {
      // Simulating API call to Balt Rewards endpoint with unified feed list
      final sampleJsonData = {
        "response": {
          "feedList": [
            {
              "id": 101,
              "type": "REEL",
              "videoUrl": "https://vjs.zencdn.net/v/oceans.mp4",
              "imageUrl": "https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_200/product/8e84d22af5a169fc.png",
              "caption": "Check out this amazing reel! 🔥 #balt #reels",
              "userId": 1,
              "userName": "balt.creative",
              "userPhoto": "https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_100/empty_user.png",
              "likesCount": "12.4K",
              "commentsCount": "1.2K",
              "sharesCount": "320",
              "isLiked": false
            },
            {
              "id": 102,
              "type": "POST",
              "videoUrl": "",
              "imageUrl": "https://images.unsplash.com/photo-1514525253161-7a46d19cd819?w=800",
              "caption": "Beautiful photo captured today 📸✨ #post",
              "userId": 1,
              "userName": "robin",
              "userPhoto": "https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_100/empty_user.png",
              "likesCount": "850",
              "commentsCount": "45",
              "sharesCount": "12",
              "isLiked": true
            }
          ]
        },
        "status": true
      };

      _parseBaltApiResponse(sampleJsonData);
    } catch (e) {
      print('Error parsing API feed: $e');
    }

    setState(() {
      _isLoadingApi = false;
    });
  }

  void _parseBaltApiResponse(Map<String, dynamic> decoded) {
    if (decoded['status'] == true && decoded['response'] != null) {
      final resp = decoded['response'];
      
      // Support single unified array ('reels' or 'feedList') as well as separate arrays
      final List<dynamic> rawFeed = [
        ...?resp['feedList'],
        ...?resp['reels'],
        ...?resp['reelsList'],
        ...?resp['postsList'],
        ...?resp['signupDealsList'],
        ...?resp['latestDealsList'],
      ];

      final List<Map<String, dynamic>> apiItems = [];
      for (final item in rawFeed) {
        final rawType = (item['type'] ?? item['productType'] ?? 'REEL').toString().toUpperCase();
        final isPost = rawType == 'POST' || rawType == 'POSE' || rawType == 'PHOTO';
        
        final videoUrl = item['videoUrl'] ?? item['dealVideo'] ?? item['mediaUrl'];
        final imageUrl = item['imageUrl'] ?? item['productImage'] ?? item['dealImage'];

        apiItems.add({
          'type': isPost ? 'POST' : 'REEL',
          'videoUrl': isPost ? null : (videoUrl ?? 'https://vjs.zencdn.net/v/oceans.mp4'),
          'imageUrl': imageUrl ?? 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_200/product/8e84d22af5a169fc.png',
          'username': item['userName'] ?? item['username'] ?? item['productAgentName'] ?? 'balt.user',
          'caption': item['caption'] ?? item['productName'] ?? '',
          'musicName': item['musicName'] ?? 'Original Sound - ${item['userName'] ?? 'Balt'}',
          'likes': item['likesCount'] ?? item['likes'] ?? '0',
          'comments': item['commentsCount'] ?? item['comments'] ?? '0',
          'shares': item['sharesCount'] ?? item['shares'] ?? '0',
          'isLiked': item['isLiked'] == true || item['productFavourite'] == 1,
          'userPhoto': item['userPhoto'] ?? item['productAgentImage'],
        });
      }

      if (apiItems.isNotEmpty) {
        setState(() {
          _reelsData.clear();
          _reelsData.addAll(apiItems);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Vertical PageView of Reels
          PageView.builder(
            controller: _feedPageController,
            scrollDirection: Axis.vertical,
            itemCount: _reelsData.length,
            onPageChanged: (index) {
              setState(() {
                _focusedReelIndex = index;
              });
            },
            itemBuilder: (context, index) {
              return ReelPlayer(
                reelData: _reelsData[index],
                isFocused: _focusedReelIndex == index,
              );
            },
          ),
          
          // Top Header Overlay Tabs
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TextButton(
                      onPressed: () {},
                      child: Text(
                        'Following',
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.6),
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 1,
                      height: 12,
                      color: Colors.white24,
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () {},
                      child: const Text(
                        'For You',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: _buildBottomNavigationBar(),
    );
  }

  Widget _buildBottomNavigationBar() {
    const Color activeColor = Colors.white;
    final Color inactiveColor = Colors.white.withOpacity(0.5);

    return Container(
      color: Colors.black,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: SafeArea(
        top: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildNavItem(0, Icons.home_filled, 'Home', activeColor, inactiveColor),
            _buildNavItem(1, Icons.explore_outlined, 'Discover', activeColor, inactiveColor),
            _buildCreateButton(),
            _buildNavItem(3, Icons.chat_bubble_outline_rounded, 'Inbox', activeColor, inactiveColor),
            _buildNavItem(4, Icons.person_outline_rounded, 'Profile', activeColor, inactiveColor),
          ],
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, IconData icon, String label, Color activeCol, Color inactiveCol) {
    final bool isActive = _activeNavIndex == index;
    return GestureDetector(
      onTap: () {
        setState(() {
          _activeNavIndex = index;
        });
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            color: isActive ? activeCol : inactiveCol,
            size: 26,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              color: isActive ? activeCol : inactiveCol,
              fontSize: 10,
              fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCreateButton() {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const NewMediaScreen()),
        );
      },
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
    );
  }

  void _showUploadPickerSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        decoration: const BoxDecoration(
          color: Color(0xFF1C1C1E),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Create Reel',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.videocam_outlined, color: Colors.white),
              ),
              title: const Text('Record Video', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Camera recorder placeholder opened')),
                );
              },
            ),
            const Divider(color: Colors.white12),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.video_library_outlined, color: Colors.white),
              ),
              title: const Text('Upload from Gallery', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Gallery selector placeholder opened')),
                );
              },
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

class ReelPlayer extends StatefulWidget {
  final Map<String, dynamic> reelData;
  final bool isFocused;

  const ReelPlayer({
    super.key,
    required this.reelData,
    required this.isFocused,
  });

  @override
  State<ReelPlayer> createState() => _ReelPlayerState();
}

class _ReelPlayerState extends State<ReelPlayer> {
  VideoPlayerController? _controller;
  AudioPlayer? _bgAudioPlayer;
  bool _isInitialized = false;
  bool _isLiked = false;
  bool _showPlayOverlay = false;
  bool _userPaused = false;
  List<Map<String, dynamic>> _videoClipsData = [];
  int _currentClipIndex = 0;

  @override
  void initState() {
    super.initState();
    _isLiked = widget.reelData['isLiked'] ?? false;
    final rawClips = widget.reelData['videoClips'] as List<dynamic>?;
    if (rawClips != null && rawClips.isNotEmpty) {
      _videoClipsData = List<Map<String, dynamic>>.from(rawClips);
    }
    if (widget.reelData['type'] != 'POST') {
      _initializeVideo();
    }
    _initializeAudio();
  }

  List<Map<String, dynamic>> _audioClipsData = [];
  List<AudioPlayer> _audioPlayersList = [];

  void _initializeAudio() async {
    final rawAudioClips = widget.reelData['audioClips'] as List<dynamic>?;
    if (rawAudioClips != null && rawAudioClips.isNotEmpty) {
      _audioClipsData = List<Map<String, dynamic>>.from(rawAudioClips);
      for (final ac in _audioClipsData) {
        final player = AudioPlayer();
        final urlStr = ac['audioUrl'] ?? ac['localPath'] ?? widget.reelData['audioUrl'] ?? widget.reelData['audioPath'];
        if (urlStr != null && urlStr.toString().isNotEmpty) {
          try {
            await player.setAudioContext(AudioContext(
              android: const AudioContextAndroid(
                contentType: AndroidContentType.music,
                usageType: AndroidUsageType.media,
                audioFocus: AndroidAudioFocus.none,
              ),
              iOS: AudioContextIOS(
                category: AVAudioSessionCategory.ambient,
                options: const {},
              ),
            ));

            if (urlStr.toString().startsWith('http')) {
              await player.setSourceUrl(urlStr.toString());
            } else {
              final file = File(urlStr.toString());
              if (file.existsSync()) {
                await player.setSourceDeviceFile(urlStr.toString());
              } else {
                await player.setSourceUrl('https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3');
              }
            }
            final vol = (ac['volume'] as num?)?.toDouble() ?? 1.0;
            await player.setVolume(vol);
            _audioPlayersList.add(player);
          } catch (e) {
            print('Multi-audio clip init error: $e');
          }
        }
      }
    } else {
      String? audioUrl = widget.reelData['audioUrl'] ?? widget.reelData['audioPath'];
      if ((audioUrl == null || audioUrl.toString().isEmpty) && widget.reelData['musicName'] != null) {
        audioUrl = 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3';
      }

      if (audioUrl != null && audioUrl.toString().isNotEmpty) {
        try {
          _bgAudioPlayer = AudioPlayer();
          await _bgAudioPlayer!.setAudioContext(AudioContext(
            android: const AudioContextAndroid(
              contentType: AndroidContentType.music,
              usageType: AndroidUsageType.media,
              audioFocus: AndroidAudioFocus.none,
            ),
            iOS: AudioContextIOS(
              category: AVAudioSessionCategory.ambient,
              options: const {},
            ),
          ));

          final urlStr = audioUrl.toString();
          if (urlStr.startsWith('http')) {
            await _bgAudioPlayer!.setSourceUrl(urlStr);
          } else {
            final file = File(urlStr);
            if (file.existsSync()) {
              await _bgAudioPlayer!.setSourceDeviceFile(urlStr);
            } else {
              await _bgAudioPlayer!.setSourceUrl('https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3');
            }
          }
          await _bgAudioPlayer!.setVolume(1.0);
          _bgAudioPlayer!.setReleaseMode(ReleaseMode.loop);
          if (widget.isFocused && mounted) {
            await _bgAudioPlayer!.resume();
          }
        } catch (e) {
          print('Audio init error: $e');
        }
      }
    }
  }

  Future<void> _initializeVideo() async {
    if (_videoClipsData.isNotEmpty) {
      await _loadClipAtIndex(_currentClipIndex);
    } else {
      final videoUrl = widget.reelData['videoUrl'];
      if (videoUrl == null || videoUrl.toString().isEmpty) return;
      await _loadVideoFromUrlOrPath(videoUrl.toString(), null);
    }
  }

  Future<void> _loadClipAtIndex(int index) async {
    if (index < 0 || index >= _videoClipsData.length) return;
    final clip = _videoClipsData[index];
    final path = clip['mediaPath'] ?? clip['mockUrl'] ?? widget.reelData['videoUrl'] ?? '';
    await _loadVideoFromUrlOrPath(path.toString(), clip);
  }

  Future<void> _loadVideoFromUrlOrPath(String path, Map<String, dynamic>? clipData) async {
    if (path.isEmpty) return;

    final oldController = _controller;
    oldController?.removeListener(_videoListener);

    try {
      if (path.startsWith('http')) {
        _controller = VideoPlayerController.networkUrl(Uri.parse(path));
      } else {
        _controller = VideoPlayerController.file(File(path));
      }

      await _controller!.initialize();
      _controller!.setLooping(false);
      _controller!.addListener(_videoListener);

      // Apply Speed multiplier
      final speed = (clipData?['speed'] as num?)?.toDouble() ?? 1.0;
      if (speed != 1.0 && speed > 0) {
        await _controller!.setPlaybackSpeed(speed);
      }

      // Apply Volume: Mute original video track only if user explicitly tapped mute
      final isMuted = widget.reelData['isMuted'] == true;
      final vol = isMuted ? 0.0 : ((clipData?['volume'] as num?)?.toDouble() ?? 1.0);
      await _controller!.setVolume(vol);

      // Apply Trim start point
      final trimStartMs = (clipData?['trimStartMs'] as num?)?.toInt() ?? (widget.reelData['trimStartMs'] as num?)?.toInt() ?? 0;
      if (trimStartMs > 0) {
        await _controller!.seekTo(Duration(milliseconds: trimStartMs));
      }

      if (widget.isFocused && mounted && !_userPaused) {
        _controller!.play();
      }

      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
      }

      oldController?.dispose();
    } catch (e) {
      print('Video init error: $e');
    }
  }

  void _videoListener() {
    if (_controller != null && _controller!.value.isInitialized && mounted) {
      // Sync multi-audio tracks or single background audio player with video position
      if (widget.isFocused && !_userPaused) {
        if (_audioPlayersList.isNotEmpty && _audioClipsData.isNotEmpty) {
          final int videoPosMs = _controller!.value.position.inMilliseconds;
          for (int i = 0; i < _audioClipsData.length && i < _audioPlayersList.length; i++) {
            final ac = _audioClipsData[i];
            final p = _audioPlayersList[i];
            final startMs = (ac['startTimeMs'] as num?)?.toInt() ?? 0;
            final durationMs = (ac['durationMs'] as num?)?.toInt() ?? 15000;
            final trimStartMs = (ac['trimStartMs'] as num?)?.toInt() ?? 0;

            final isWithinWindow = videoPosMs >= startMs && videoPosMs < (startMs + durationMs);

            if (_controller!.value.isPlaying && isWithinWindow) {
              if (p.state != PlayerState.playing) {
                final offsetMs = trimStartMs + (videoPosMs - startMs);
                p.seek(Duration(milliseconds: offsetMs.clamp(0, 300000))).then((_) {
                  p.resume();
                });
              }
            } else {
              if (p.state == PlayerState.playing) {
                p.pause();
              }
            }
          }
        } else if (_bgAudioPlayer != null) {
          if (_controller!.value.isPlaying && _bgAudioPlayer!.state != PlayerState.playing) {
            _bgAudioPlayer!.resume();
          }
        }
      }

      final clipData = _videoClipsData.isNotEmpty ? _videoClipsData[_currentClipIndex] : null;
      final trimStartMs = (clipData?['trimStartMs'] as num?)?.toInt() ?? (widget.reelData['trimStartMs'] as num?)?.toInt() ?? 0;
      final trimEndMs = (clipData?['trimEndMs'] as num?)?.toInt() ?? (widget.reelData['trimEndMs'] as num?)?.toInt() ?? 0;

      final isAtEnd = (trimEndMs > 0 && _controller!.value.position.inMilliseconds >= trimEndMs) ||
          (_controller!.value.position >= _controller!.value.duration);

      if (isAtEnd) {
        if (_videoClipsData.length > 1) {
          // Advance to next clip in sequence
          _currentClipIndex = (_currentClipIndex + 1) % _videoClipsData.length;
          _loadClipAtIndex(_currentClipIndex);
        } else {
          // Loop current single clip
          _controller!.seekTo(Duration(milliseconds: trimStartMs)).then((_) {
            if (widget.isFocused && !_userPaused && mounted && _controller != null) {
              _controller!.play();
            }
          });
        }
      }
    }
  }

  @override
  void didUpdateWidget(covariant ReelPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isFocused != oldWidget.isFocused) {
      _userPaused = false;
    }
    if (widget.isFocused) {
      if (!_userPaused) {
        if (_isInitialized && _controller != null) {
          _controller!.play();
        }
        _bgAudioPlayer?.resume();
      }
    } else {
      if (_isInitialized && _controller != null) {
        _controller!.pause();
      }
      _bgAudioPlayer?.pause();
      for (final p in _audioPlayersList) {
        p.pause();
      }
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_videoListener);
    _controller?.dispose();
    _bgAudioPlayer?.stop();
    _bgAudioPlayer?.dispose();
    for (final p in _audioPlayersList) {
      p.stop();
      p.dispose();
    }
    super.dispose();
  }

  void _togglePlay() {
    if (_controller == null || !_isInitialized) return;
    if (_controller!.value.isPlaying) {
      _controller!.pause();
      _bgAudioPlayer?.pause();
      setState(() {
        _showPlayOverlay = true;
        _userPaused = true;
      });
    } else {
      _controller!.play();
      _bgAudioPlayer?.resume();
      setState(() {
        _showPlayOverlay = false;
        _userPaused = false;
      });
    }
  }

  ColorFilter? _getFilterByName(String? name) {
    if (name == null || name == 'Normal' || name == 'No effect') return null;
    final n = name.toLowerCase();
    if (n.contains('aqua') || n.contains('glitter')) {
      return const ColorFilter.mode(Color(0x4400BFFF), BlendMode.color);
    } else if (n.contains('tiny') || n.contains('army')) {
      return const ColorFilter.mode(Color(0x330000FF), BlendMode.color);
    } else if (n.contains('fisheye')) {
      return const ColorFilter.mode(Color(0x3300E5FF), BlendMode.color);
    } else if (n.contains('bloom')) {
      return const ColorFilter.mode(Color(0x44FF1493), BlendMode.color);
    } else if (n.contains('black') || n.contains('mono') || n.contains('bw')) {
      return const ColorFilter.matrix(<double>[
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.33, 0.59, 0.11, 0.0, 0.0,
        0.0,  0.0,  0.0,  1.0, 0.0,
      ]);
    } else if (n.contains('dazzling') || n.contains('sepia') || n.contains('warm') || n.contains('classic')) {
      return const ColorFilter.matrix(<double>[
        0.393, 0.769, 0.189, 0.0, 0.0,
        0.349, 0.686, 0.168, 0.0, 0.0,
        0.272, 0.534, 0.131, 0.0, 0.0,
        0.0,   0.0,   0.0,   1.0, 0.0,
      ]);
    } else if (n.contains('summer') || n.contains('sun')) {
      return const ColorFilter.mode(Color(0x33FFA500), BlendMode.color);
    } else if (n.contains('twilight')) {
      return const ColorFilter.mode(Color(0x444B0082), BlendMode.color);
    } else if (n.contains('idyllic')) {
      return const ColorFilter.mode(Color(0x33FFB6C1), BlendMode.color);
    } else if (n.contains('flame') || n.contains('fire')) {
      return const ColorFilter.mode(Color(0x33FF4500), BlendMode.color);
    } else if (n.contains('vintage')) {
      return const ColorFilter.matrix(<double>[
        0.9, 0.0, 0.0, 0.0, 0.0,
        0.0, 0.8, 0.0, 0.0, 0.0,
        0.0, 0.0, 0.5, 0.0, 0.0,
        0.0, 0.0, 0.0, 1.0, 0.0,
      ]);
    } else if (n.contains('neon')) {
      return const ColorFilter.mode(Color(0x3300FFFF), BlendMode.color);
    } else if (n.contains('cyberpunk')) {
      return const ColorFilter.mode(Color(0x339400D3), BlendMode.color);
    } else if (n.contains('golden')) {
      return const ColorFilter.mode(Color(0x33FF8C00), BlendMode.color);
    }
    return const ColorFilter.matrix(<double>[
      0.393, 0.769, 0.189, 0.0, 0.0,
      0.349, 0.686, 0.168, 0.0, 0.0,
      0.272, 0.534, 0.131, 0.0, 0.0,
      0.0,   0.0,   0.0,   1.0, 0.0,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final isPost = widget.reelData['type'] == 'POST';
    final imageUrl = widget.reelData['imageUrl'];
    final clipData = _videoClipsData.isNotEmpty ? _videoClipsData[_currentClipIndex] : null;
    final isFitMode = clipData?['isFitMode'] == true;
    final activeFilterName = clipData?['filterName'] ?? widget.reelData['filterName'];
    final filter = _getFilterByName(activeFilterName);
    final textClips = widget.reelData['textClips'] as List<dynamic>?;
    final stickers = widget.reelData['stickers'] as List<dynamic>?;

    Widget mediaContent;

    if (isPost) {
      mediaContent = InteractiveViewer(
        minScale: 1.0,
        maxScale: 3.0,
        child: Center(
          child: imageUrl != null && imageUrl.toString().startsWith('http')
              ? Image.network(
                  imageUrl,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => Container(color: Colors.black),
                )
              : (imageUrl != null && File(imageUrl).existsSync()
                  ? Image.file(
                      File(imageUrl),
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Container(color: Colors.black),
                    )
                  : Container(color: Colors.black)),
        ),
      );
    } else if (_isInitialized && _controller != null) {
      mediaContent = Center(
        child: AspectRatio(
          aspectRatio: _controller!.value.aspectRatio > 0 ? _controller!.value.aspectRatio : 9 / 16,
          child: FittedBox(
            fit: isFitMode ? BoxFit.contain : BoxFit.cover,
            child: SizedBox(
              width: _controller!.value.size.width > 0 ? _controller!.value.size.width : 1080,
              height: _controller!.value.size.height > 0 ? _controller!.value.size.height : 1920,
              child: VideoPlayer(_controller!),
            ),
          ),
        ),
      );
    } else {
      mediaContent = const Center(
        child: CircularProgressIndicator(
          valueColor: AlwaysStoppedAnimation<Color>(Colors.white38),
        ),
      );
    }

    if (filter != null) {
      mediaContent = ColorFiltered(
        colorFilter: filter,
        child: mediaContent,
      );
    }

    return GestureDetector(
      onTap: isPost ? null : _togglePlay,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Background Media (Video or Image Post with ColorFilter)
          mediaContent,

          // Text Overlay Clips
          if (textClips != null && textClips.isNotEmpty)
            for (final tc in textClips)
              Positioned(
                left: (tc['positionDx'] as num? ?? 0.3).toDouble() * MediaQuery.of(context).size.width,
                top: (tc['positionDy'] as num? ?? 0.4).toDouble() * MediaQuery.of(context).size.height,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: tc['hasBackground'] == true
                        ? (tc['color'] != null ? Color(tc['color'] as int) : Colors.black)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    tc['text']?.toString() ?? '',
                    style: TextStyle(
                      color: tc['hasBackground'] == true
                          ? Colors.black
                          : (tc['color'] != null ? Color(tc['color'] as int) : Colors.white),
                      fontSize: (tc['fontSize'] as num?)?.toDouble() ?? 24.0,
                      fontWeight: FontWeight.bold,
                      shadows: tc['hasBackground'] == true
                          ? null
                          : const [Shadow(offset: Offset(1, 1), blurRadius: 4, color: Colors.black87)],
                    ),
                  ),
                ),
              ),

          // Sticker Overlays
          if (stickers != null && stickers.isNotEmpty)
            for (int i = 0; i < stickers.length; i++)
              Positioned(
                left: 100.0 + (i * 40),
                top: 220.0 + (i * 40),
                child: Text(
                  stickers[i].toString(),
                  style: const TextStyle(fontSize: 44),
                ),
              ),

          // Play Overlay Icon when paused
          if (!isPost && _isInitialized && _controller != null && !_controller!.value.isPlaying)
            Center(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.5),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.play_arrow,
                  size: 45,
                  color: Colors.white,
                ),
              ),
            ),

          // Gradient Overlay bottom
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              height: 200,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    Colors.black.withOpacity(0.6),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ),

          // Right Overlay Controls (Likes, Comments, Shares, Profile)
          Positioned(
            right: 12,
            bottom: 100,
            child: Column(
              children: [
                _buildProfileAvatar(),
                const SizedBox(height: 20),
                _buildControlButton(
                  _isLiked ? Icons.favorite : Icons.favorite_border,
                  widget.reelData['likes'],
                  color: _isLiked ? Colors.red : Colors.white,
                  onTap: () {
                    setState(() {
                      _isLiked = !_isLiked;
                    });
                  },
                ),
                const SizedBox(height: 16),
                _buildControlButton(
                  Icons.chat_bubble_outline_rounded,
                  widget.reelData['comments'],
                  onTap: () {},
                ),
                const SizedBox(height: 16),
                _buildControlButton(
                  Icons.share_outlined,
                  widget.reelData['shares'],
                  onTap: () {},
                ),
              ],
            ),
          ),

          // Bottom Info Overlay (Username, Caption, Music info)
          Positioned(
            left: 16,
            bottom: 40,
            right: 80,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '@${widget.reelData['username']}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  widget.reelData['caption'],
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                    height: 1.3,
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(
                      Icons.music_note_rounded,
                      color: Colors.white70,
                      size: 16,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        widget.reelData['musicName'],
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileAvatar() {
    final String firstLetter = widget.reelData['username']?[0]?.toUpperCase() ?? 'U';
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.5),
      ),
      child: CircleAvatar(
        backgroundColor: Colors.white24,
        child: Text(
          firstLetter,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
      ),
    );
  }

  Widget _buildControlButton(IconData icon, String count, {Color color = Colors.white, VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Icon(
            icon,
            size: 32,
            color: color,
          ),
          const SizedBox(height: 4),
          Text(
            count,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
