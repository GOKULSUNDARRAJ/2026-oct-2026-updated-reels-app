import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'profile_reels_player_screen.dart';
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
    _loadSavedReels();
  }

  Future<void> _loadSavedReels() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedJson = prefs.getString('saved_reels_json');
      if (savedJson != null && savedJson.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(savedJson);
        if (mounted) {
          setState(() {
            _savedReels = List<Map<String, dynamic>>.from(decoded);
            _isLoading = false;
          });
          return;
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        title: const Text('Saved Reels', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFFFB800)))
          : (_savedReels.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.bookmark_border, color: Colors.white38, size: 64),
                      SizedBox(height: 16),
                      Text(
                        'No saved reels yet',
                        style: TextStyle(color: Colors.white70, fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Save reels by tapping the bookmark icon while watching!',
                        style: TextStyle(color: Colors.white38, fontSize: 13),
                      ),
                    ],
                  ),
                )
              : GridView.builder(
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
                    final imageUrl = item['imageUrl']?.toString() ?? '';
                    final videoUrl = item['videoUrl']?.toString() ?? '';

                    return GestureDetector(
                      onTap: () async {
                        final dynamic navResult = await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ProfileReelsPlayerScreen(
                              reels: _savedReels,
                              initialIndex: index,
                            ),
                          ),
                        );
                        if (navResult is int && mounted) {
                          Navigator.pop(context, navResult);
                        }
                      },
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          imageUrl.isNotEmpty
                              ? Image.network(imageUrl, fit: BoxFit.cover)
                              : Container(color: Colors.grey[900]),
                          if (videoUrl.isNotEmpty)
                            const Positioned(
                              top: 6,
                              right: 6,
                              child: Icon(Icons.play_arrow, color: Colors.white, size: 20),
                            ),
                        ],
                      ),
                    );
                  },
                )),
    );
  }
}
