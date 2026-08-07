import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_config.dart';
import 'direct_chat_screen.dart';
import 'home_screen.dart';

class BrandProfileScreen extends StatefulWidget {
  final String brandName;
  final String brandLogo;
  final String bio;
  final String category;
  final String phone;
  final String website;

  const BrandProfileScreen({
    Key? key,
    required this.brandName,
    required this.brandLogo,
    required this.bio,
    required this.category,
    required this.phone,
    required this.website,
  }) : super(key: key);

  @override
  State<BrandProfileScreen> createState() => _BrandProfileScreenState();
}

class _BrandProfileScreenState extends State<BrandProfileScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isFollowing = false;
  int? _targetUserId;
  String? _targetUserRole;
  bool _isLoading = true;
  int _followersCount = 578;

  // Static list of food deal images to populate the grid
  final List<Map<String, dynamic>> _deals = [
    {
      'imageUrl': 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=500',
      'isReel': true,
    },
    {
      'imageUrl': 'https://images.unsplash.com/photo-1550547660-d9450f859349?w=500',
      'isReel': false,
    },
    {
      'imageUrl': 'https://images.unsplash.com/photo-1571066811602-71683a3f680d?w=500',
      'isReel': false,
    },
    {
      'imageUrl': 'https://images.unsplash.com/photo-1606755962773-d324e0a13086?w=500',
      'isReel': false,
    },
    {
      'imageUrl': 'https://images.unsplash.com/photo-1594212699903-ec8a3eca50f5?w=500',
      'isReel': true,
    },
    {
      'imageUrl': 'https://images.unsplash.com/photo-1610614819513-58e34989848b?w=500',
      'isReel': true,
    },
    {
      'imageUrl': 'https://images.unsplash.com/photo-1586190848861-99aa4a171e90?w=500',
      'isReel': true,
    },
    {
      'imageUrl': 'https://images.unsplash.com/photo-1551782450-a2132b4ba21d?w=500',
      'isReel': false,
    },
    {
      'imageUrl': 'https://images.unsplash.com/photo-1534790566855-4cb788d389ec?w=500',
      'isReel': true,
    },
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _initializeFollowStatus();
    FeedPostFollowButton.globalFollowNotifier.addListener(_onGlobalFollowChanged);
  }

  @override
  void dispose() {
    FeedPostFollowButton.globalFollowNotifier.removeListener(_onGlobalFollowChanged);
    _tabController.dispose();
    super.dispose();
  }

  void _onGlobalFollowChanged() {
    final event = FeedPostFollowButton.globalFollowNotifier.value;
    if (event != null && mounted) {
      final uname = event['username']?.toString();
      final isF = event['isFollowing'] == true;
      if (uname != null && uname.trim().toLowerCase() == widget.brandName.trim().toLowerCase()) {
        setState(() {
          _isFollowing = isF;
        });
      }
    }
  }

  Future<void> _initializeFollowStatus() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userRole = prefs.getString('userRole') ?? 'user';
      final userName = prefs.getString('userName') ?? '';

      // 0. Check local SharedPreferences immediately!
      final isFollowedLocally = prefs.getBool('following_${widget.brandName}') == true;
      if (mounted) {
        setState(() {
          _isFollowing = isFollowedLocally;
        });
      }

      // If the owner is viewing their own restaurant page, do not mark as Following
      if (userRole == 'shopowner' && userName == widget.brandName) {
        setState(() {
          _isFollowing = false;
          _isLoading = false;
        });
        return;
      }

      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      if (token == null) {
        setState(() => _isLoading = false);
        return;
      }

      // 1. Resolve brandName to user ID in the backend
      final userResponse = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/auth/user-by-name/${Uri.encodeComponent(widget.brandName)}'),
      );

      if (userResponse.statusCode == 200) {
        final userData = jsonDecode(userResponse.body);
        _targetUserId = userData['id'];
        _targetUserRole = userData['role'];

        if (_targetUserId != null) {
          // 2. Fetch current follow status
          final statusResponse = await http.get(
            Uri.parse('${ApiConfig.baseUrl}/auth/follow-status/$_targetUserId'),
            headers: {'Authorization': 'Bearer $token'},
          );

          if (statusResponse.statusCode == 200) {
            final statusData = jsonDecode(statusResponse.body);
            final isF = statusData['following'] ?? isFollowedLocally;
            await prefs.setBool('following_${widget.brandName}', isF);
            FeedPostFollowButton.globalFollowNotifier.value = {
              'username': widget.brandName,
              'isFollowing': isF,
            };
            setState(() {
              _isFollowing = isF;
              _followersCount = statusData['followersCount'] ?? 578;
            });
          }
        }
      }
    } catch (e) {
      debugPrint("Error initializing follow status: $e");
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _toggleFollow() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userRole = prefs.getString('userRole') ?? 'user';
      final userName = prefs.getString('userName') ?? '';

      if (userRole == 'shopowner' && userName == widget.brandName) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Owners cannot follow their own restaurant."),
            backgroundColor: Colors.orangeAccent,
          ),
        );
        return;
      }

      if (_targetUserId == null) return;
      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
      if (token == null) return;

      final url = _isFollowing
          ? '${ApiConfig.baseUrl}/auth/unfollow'
          : '${ApiConfig.baseUrl}/auth/follow';

      final response = await http.post(
        Uri.parse(url),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'followingId': _targetUserId}),
      );

      if (response.statusCode == 200) {
        final newFollow = !_isFollowing;
        await prefs.setBool('following_${widget.brandName}', newFollow);
        FeedPostFollowButton.globalFollowNotifier.value = {
          'username': widget.brandName,
          'isFollowing': newFollow,
        };
        setState(() {
          _isFollowing = newFollow;
          if (_isFollowing) {
            _followersCount++;
          } else {
            _followersCount--;
          }
        });
      } else {
        final errorData = jsonDecode(response.body);
        final errorMsg = errorData['error'] ?? 'Failed to update follow status';
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(errorMsg),
              backgroundColor: Colors.redAccent,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint("Error toggling follow: $e");
    }
  }

  Future<void> _handleMessageTap() async {
    final prefs = await SharedPreferences.getInstance();
    final myRole = prefs.getString('userRole') ?? 'user';

    // Rule 1: Customers CANNOT message other customers (Only Shops)
    if (myRole == 'user' && _targetUserRole == 'user') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Customers can only message registered Shops.'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 3),
        ),
      );
      return;
    }

    // Rule 2: Customer can ONLY message Shop IF they follow the shop!
    if (myRole == 'user' && !_isFollowing) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: const Color(0xFF22252B),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.lock, color: Color(0xFFFFB800), size: 24),
              SizedBox(width: 8),
              Text('Follow Required', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Text(
            'You must follow ${widget.brandName} before you can send them a direct message.',
            style: const TextStyle(color: Colors.white70, fontSize: 14),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel', style: TextStyle(color: Colors.white38)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE9610B),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () async {
                Navigator.pop(context);
                await _toggleFollow();
                if (_isFollowing && mounted) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DirectChatScreen(
                        targetUsername: widget.brandName,
                        targetUserPhoto: widget.brandLogo,
                        targetRole: _targetUserRole ?? 'shopowner',
                      ),
                    ),
                  );
                }
              },
              child: const Text('Follow & Message', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
      return;
    }

    // Allowed -> Open DirectChatScreen
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DirectChatScreen(
          targetUsername: widget.brandName,
          targetUserPhoto: widget.brandLogo,
          targetRole: _targetUserRole ?? 'shopowner',
        ),
      ),
    );
  }



  void _showFollowListBottomSheet(String type, int targetId) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (BuildContext context) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.7,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.symmetric(vertical: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.black12,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(
                  type == 'followers' ? 'Followers' : 'Following',
                  style: const TextStyle(
                    color: Colors.black,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const Divider(color: Colors.black12),
              Expanded(
                child: FutureBuilder<List<dynamic>>(
                  future: () async {
                    try {
                      final prefs = await SharedPreferences.getInstance();
                      final token = prefs.getString('jwtToken') ?? prefs.getString('auth_token');
                      if (token == null) return [];

                      final response = await http.get(
                        Uri.parse('${ApiConfig.baseUrl}/user/$type/$targetId'),
                        headers: {'Authorization': 'Bearer $token'},
                      );

                      if (response.statusCode == 200) {
                        return jsonDecode(response.body) as List<dynamic>;
                      }
                    } catch (e) {
                      debugPrint("Error fetching follow list: $e");
                    }
                    return [];
                  }(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator(color: Color(0xFFE9610B)));
                    }
                    if (snapshot.hasError || !snapshot.hasData || snapshot.data!.isEmpty) {
                      return Center(
                        child: Text(
                          type == 'followers' ? 'No followers yet' : 'Not following anyone yet',
                          style: const TextStyle(color: Colors.black54, fontSize: 16),
                        ),
                      );
                    }
                    final list = snapshot.data!;
                    return ListView.builder(
                      physics: const BouncingScrollPhysics(),
                      itemCount: list.length,
                      itemBuilder: (context, index) {
                        final item = list[index];
                        final username = item['username'] ?? 'User';
                        final bio = item['bio'] ?? 'Welcome to my profile!';
                        return ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: Color(0xFFE9610B),
                            child: Icon(Icons.person, color: Colors.white),
                          ),
                          title: Text(
                            username,
                            style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            bio,
                            style: const TextStyle(color: Colors.black54),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF5F5F5),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.black12),
                            ),
                            child: const Text(
                              'Message',
                              style: TextStyle(color: Colors.black87, fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black, size: 28),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.brandName,
          style: const TextStyle(
            color: Colors.black,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_none, color: Colors.black, size: 28),
            onPressed: () {},
          ),
        ],
      ),
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) {
          return [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Brand Logo and Stats Row
                    Row(
                      children: [
                        Container(
                          width: 85,
                          height: 85,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                            border: Border.all(color: Colors.black12),
                            image: DecorationImage(
                              image: NetworkImage(widget.brandLogo),
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(width: 32),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: const [
                            Text(
                              '18',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: Colors.black,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Deals',
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.black54,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 40),
                         GestureDetector(
                          onTap: () {
                            if (_targetUserId != null) {
                              _showFollowListBottomSheet('followers', _targetUserId!);
                            }
                          },
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '$_followersCount',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.black,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Followers',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.black54,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Brand Name
                    Text(
                      widget.brandName,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.black,
                      ),
                    ),
                    const SizedBox(height: 6),

                    // Bio
                    Text(
                      widget.bio,
                      style: const TextStyle(
                        fontSize: 15,
                        color: Colors.black87,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Tags & Details
                    Row(
                      children: [
                        const Icon(Icons.restaurant_menu, size: 18, color: Colors.black54),
                        const SizedBox(width: 8),
                        Text(
                          widget.category,
                          style: const TextStyle(fontSize: 14, color: Colors.black87, fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(Icons.phone, size: 18, color: Colors.black54),
                        const SizedBox(width: 8),
                        Text(
                          widget.phone,
                          style: const TextStyle(fontSize: 14, color: Colors.black87),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(Icons.launch, size: 18, color: Color(0xFF1E88E5)),
                        const SizedBox(width: 8),
                        Text(
                          widget.website,
                          style: const TextStyle(
                            fontSize: 14,
                            color: Color(0xFF1E88E5),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Following and Message Buttons
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _isLoading ? null : _toggleFollow,
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Colors.black12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              backgroundColor: _isFollowing ? Colors.white : const Color(0xFFE9610B),
                            ),
                            child: _isLoading
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>(Colors.grey),
                                    ),
                                  )
                                : Text(
                                    _isFollowing ? 'Following' : 'Follow',
                                    style: TextStyle(
                                      color: _isFollowing ? Colors.black : Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _handleMessageTap,
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Colors.black12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            child: const Text(
                              'Message',
                              style: TextStyle(
                                color: Colors.black,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: TabBar(
                controller: _tabController,
                indicatorColor: Colors.black,
                indicatorWeight: 3.0,
                labelColor: Colors.black,
                unselectedLabelColor: Colors.black26,
                tabs: const [
                  Tab(icon: Icon(Icons.grid_on, size: 28)),
                  Tab(icon: Icon(Icons.local_offer_outlined, size: 28)),
                ],
              ),
            ),
          ];
        },
        body: TabBarView(
          controller: _tabController,
          children: [
            // Grid of Deals View
            GridView.builder(
              padding: const EdgeInsets.all(2.0),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 2.0,
                mainAxisSpacing: 2.0,
                childAspectRatio: 1.0,
              ),
              itemCount: _deals.length,
              itemBuilder: (context, index) {
                final deal = _deals[index];
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.network(
                      deal['imageUrl'],
                      fit: BoxFit.cover,
                    ),
                    if (deal['isReel'])
                      const Positioned(
                        top: 8,
                        right: 8,
                        child: Icon(
                          Icons.play_circle_outline,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                  ],
                );
              },
            ),
            // Tags/Offers list view placeholder
            const Center(
              child: Text(
                'Exclusive Coupons & Tags',
                style: TextStyle(color: Colors.black54, fontSize: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
