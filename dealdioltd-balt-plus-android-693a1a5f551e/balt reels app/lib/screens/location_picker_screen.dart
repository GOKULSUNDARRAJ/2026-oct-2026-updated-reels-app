import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
class BaltMapLocationPickerScreen extends StatefulWidget {
  final String initialCity;
  const BaltMapLocationPickerScreen({super.key, required this.initialCity});

  @override
  State<BaltMapLocationPickerScreen> createState() => _BaltMapLocationPickerScreenState();
}

class _BaltMapLocationPickerScreenState extends State<BaltMapLocationPickerScreen> {
  static const String _googleMapsApiKey = 'AIzaSyASiTb1ARp9DmK4Z7sU65ICD6ukJztcsmo';
  final MapController _mapController = MapController();

  double _userLat = 13.0527;
  double _userLng = 80.2233;
  String _addressText = "Lakshmi Towers, Director's Colony, Kodambakkam, Chennai, Tamil Nadu";
  String _selectedPlaceName = 'Lakshmi Towers';
  bool _isLoading = false;
  int _selectedRecentIndex = 0;

  List<Map<String, String>> _recentSearches = [];
  static const String _keyRecentSearches = 'custom_map_recent_searches';

  @override
  void initState() {
    super.initState();
    debugPrint("LOGCAT_DEBUG: [BaltMap] Map screen opened. Initial City: ${widget.initialCity}");
    _loadRecentSearches();
    _autoDetectGpsLocation();
  }

  Future<void> _loadRecentSearches() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(_keyRecentSearches);
    if (jsonStr != null && jsonStr.isNotEmpty) {
      try {
        final List<dynamic> list = json.decode(jsonStr);
        if (mounted) {
          setState(() {
            _recentSearches = list.map((item) => Map<String, String>.from(item)).toList();
          });
          debugPrint("LOGCAT_DEBUG: [BaltMap] Loaded ${_recentSearches.length} recent searches from SharedPreferences.");
        }
      } catch (e) {
        debugPrint('LOGCAT_DEBUG: [BaltMap] Error loading recent searches: $e');
      }
    }

    if (_recentSearches.isEmpty) {
      _recentSearches = [
        {
          'primary': 'Lakshmi Towers',
          'secondary': "Director's Colony, Kodambakkam, Chennai",
          'tag': 'Near You',
          'lat': '13.0527',
          'lng': '80.2233',
        },
        {
          'primary': 'Balt Rewards (Park Rd)',
          'secondary': '18-20, Park Rd, London, N8 8TD',
          'tag': 'Popular',
          'lat': '51.5833',
          'lng': '-0.1167',
        },
        {
          'primary': 'Balt Express (High St)',
          'secondary': '42 High Street, London, N8 7NX',
          'tag': 'Express',
          'lat': '51.5890',
          'lng': '-0.1120',
        },
        {
          'primary': 'Balt Superstore (Broadway)',
          'secondary': '105 Broadway, Crouch End, London, N8 8AA',
          'tag': 'Superstore',
          'lat': '51.5780',
          'lng': '-0.1240',
        },
      ];
    }
  }

  Future<void> _saveRecentSearch(Map<String, String> item) async {
    final prefs = await SharedPreferences.getInstance();
    _recentSearches.removeWhere((element) =>
        element['primary']?.toLowerCase() == item['primary']?.toLowerCase());
    _recentSearches.insert(0, item);
    if (_recentSearches.length > 10) {
      _recentSearches = _recentSearches.sublist(0, 10);
    }
    await prefs.setString(_keyRecentSearches, json.encode(_recentSearches));
    if (mounted) setState(() {});
    debugPrint("LOGCAT_DEBUG: [BaltMap] Saved recent search: '${item['primary']}' to SharedPreferences.");
  }

  Future<void> _openSearchPage() async {
    debugPrint("LOGCAT_DEBUG: [BaltMap] Opening SearchLocationScreen page...");
    final result = await Navigator.push<Map<String, String>>(
      context,
      MaterialPageRoute(builder: (context) => const SearchLocationScreen()),
    );

    if (result != null) {
      final primary = result['primary'] ?? '';
      final secondary = result['secondary'] ?? '';
      final lat = double.tryParse(result['lat'] ?? '') ?? 13.0527;
      final lng = double.tryParse(result['lng'] ?? '') ?? 80.2233;

      final fullAddress = primary + (secondary.isNotEmpty ? ', $secondary' : '');

      await _saveRecentSearch({
        'primary': primary,
        'secondary': secondary,
        'tag': result['tag'] ?? 'Saved',
        'lat': lat.toString(),
        'lng': lng.toString(),
      });

      setState(() {
        _selectedPlaceName = primary;
        _addressText = fullAddress;
        _userLat = lat;
        _userLng = lng;
        _selectedRecentIndex = 0;
      });

      debugPrint("LOGCAT_DEBUG: [BaltMap] Map moving to selected place: '$primary' (Lat: $lat, Lng: $lng)");
      _mapController.move(ll.LatLng(lat, lng), 14.0);
    }
  }

  Future<void> _autoDetectGpsLocation() async {
    debugPrint("LOGCAT_DEBUG: [BaltMap] Auto-detecting GPS location...");
    setState(() => _isLoading = true);
    try {
      final response = await http.get(Uri.parse('https://ipapi.co/json/')).timeout(const Duration(seconds: 4));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final city = data['city']?.toString() ?? 'Chennai';
        final region = data['region']?.toString() ?? 'Tamil Nadu';
        final country = data['country_name']?.toString() ?? 'India';
        final double? lat = (data['latitude'] as num?)?.toDouble();
        final double? lng = (data['longitude'] as num?)?.toDouble();

        if (mounted) {
          final address = '$region, $country';
          setState(() {
            _selectedPlaceName = city;
            _addressText = '$city, $address';
            if (lat != null && lng != null) {
              _userLat = lat;
              _userLng = lng;
            }
            _selectedRecentIndex = 0;
          });

          await _saveRecentSearch({
            'primary': city,
            'secondary': address,
            'tag': 'GPS',
            'lat': _userLat.toString(),
            'lng': _userLng.toString(),
          });

          debugPrint("LOGCAT_DEBUG: [BaltMap] GPS location detected: $city (Lat: $_userLat, Lng: $_userLng)");
          _mapController.move(ll.LatLng(_userLat, _userLng), 14.0);
        }
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [BaltMap] GPS detection error: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: Stack(
        children: [
          // 1. FULL-SCREEN BACKGROUND MAP
          Positioned.fill(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: ll.LatLng(_userLat, _userLng),
                    initialZoom: 13.0,
                    onTap: (_, point) {
                      debugPrint("LOGCAT_DEBUG: [BaltMap] Map tapped at Lat: ${point.latitude}, Lng: ${point.longitude}");
                      setState(() {
                        _userLat = point.latitude;
                        _userLng = point.longitude;
                        _selectedPlaceName = "Selected Pin Location";
                        _addressText = "${_userLat.toStringAsFixed(4)}, ${_userLng.toStringAsFixed(4)}";
                      });
                      _mapController.move(point, 14.0);
                    },
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: 'https://mt1.google.com/vt/lyrs=m&x={x}&y={y}&z={z}',
                      userAgentPackageName: 'balt.mydd.app',
                    ),
                    CircleLayer(
                      circles: [
                        CircleMarker(
                          point: ll.LatLng(_userLat, _userLng),
                          radius: 140,
                          useRadiusInMeter: false,
                          color: const Color(0xFF64C382).withOpacity(0.40),
                          borderColor: const Color(0xFF4CAE6B),
                          borderStrokeWidth: 2,
                        ),
                      ],
                    ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: ll.LatLng(_userLat, _userLng),
                          width: 44,
                          height: 44,
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFFFF8000),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 3),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFFF8000).withOpacity(0.4),
                                  blurRadius: 10,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                            child: const Icon(Icons.location_on, color: Colors.white, size: 24),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                // Floating Circular Back Button
                Positioned(
                  top: MediaQuery.of(context).padding.top + 10,
                  left: 16,
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2)),
                      ],
                    ),
                    child: IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.black, size: 22),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 2. EXPANDABLE DRAGGABLE BOTTOM SHEET
          DraggableScrollableSheet(
            initialChildSize: 0.58,
            minChildSize: 0.35,
            maxChildSize: 0.94,
            builder: (context, scrollController) {
              return Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.12),
                      blurRadius: 16,
                      offset: const Offset(0, -4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    // Drag Handle Pill
                    const SizedBox(height: 10),
                    Container(
                      width: 44,
                      height: 5,
                      decoration: BoxDecoration(
                        color: const Color(0xFFCBD5E1),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Header Title & GPS Button
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        children: [
                          const Text(
                            'Select Location',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                          ),
                          const Spacer(),
                          GestureDetector(
                            onTap: _autoDetectGpsLocation,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFFFF8000), Color(0xFFFA4716)],
                                ),
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFFFA4716).withOpacity(0.3),
                                    blurRadius: 4,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  if (_isLoading)
                                    const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                    )
                                  else
                                    const Icon(Icons.my_location, color: Colors.white, size: 14),
                                  const SizedBox(width: 5),
                                  const Text(
                                    'GPS',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // SEARCH BAR BUTTON (OPENS DEDICATED CUSTOM SEARCH PAGE MATCHING BALT APP)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: GestureDetector(
                        onTap: _openSearchPage,
                        child: Container(
                          height: 46,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.search, color: Color(0xFF64748B), size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _selectedPlaceName.isNotEmpty ? _selectedPlaceName : 'Search Location / Store',
                                  style: TextStyle(
                                    color: _selectedPlaceName.isNotEmpty ? Colors.black : const Color(0xFF94A3B8),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // RECENT SEARCHES LISTVIEW
                    Expanded(
                      child: ListView.builder(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        itemCount: _recentSearches.length,
                        itemBuilder: (context, index) {
                          final item = _recentSearches[index];
                          final isSelected = _selectedRecentIndex == index;

                          return _buildLocationItemCard(
                            item: item,
                            isSelected: isSelected,
                            onTap: () {
                              final primary = item['primary'] ?? '';
                              final secondary = item['secondary'] ?? '';
                              final lat = double.tryParse(item['lat'] ?? '') ?? 13.0527;
                              final lng = double.tryParse(item['lng'] ?? '') ?? 80.2233;

                              debugPrint("LOGCAT_DEBUG: [BaltMap] User tapped recent search item: '$primary' (Lat: $lat, Lng: $lng)");
                              setState(() {
                                _selectedRecentIndex = index;
                                _userLat = lat;
                                _userLng = lng;
                                _selectedPlaceName = primary;
                                _addressText = primary + (secondary.isNotEmpty ? ', $secondary' : '');
                              });
                              _mapController.move(ll.LatLng(lat, lng), 14.0);
                            },
                          );
                        },
                      ),
                    ),

                    // Sleek Black Pill Confirm Action Button
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 52,
                              child: ElevatedButton(
                                onPressed: () {
                                  debugPrint("LOGCAT_DEBUG: [BaltMap] Confirmed 'Select Location': '$_selectedPlaceName'");
                                  Navigator.pop(context, _selectedPlaceName);
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF111111),
                                  elevation: 4,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(26),
                                  ),
                                ),
                                child: const Text(
                                  'Select Location',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Container(
                            height: 52,
                            width: 52,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              shape: BoxShape.circle,
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: IconButton(
                              icon: const Icon(Icons.my_location, color: Colors.black87),
                              onPressed: _autoDetectGpsLocation,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildLocationItemCard({
    required Map<String, String> item,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final primary = item['primary'] ?? '';
    final secondary = item['secondary'] ?? '';
    final tag = item['tag'] ?? 'Saved';

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFFFF7ED) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? const Color(0xFFFF8000) : const Color(0xFFE2E8F0),
            width: isSelected ? 2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: isSelected
                  ? const Color(0xFFFF8000).withOpacity(0.12)
                  : Colors.black.withOpacity(0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: isSelected ? const Color(0xFFFF8000) : const Color(0xFFF1F5F9),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.location_on,
                color: isSelected ? Colors.white : const Color(0xFF64748B),
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          primary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Colors.black,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? const Color(0xFFFF8000).withOpacity(0.15)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          tag,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isSelected
                                ? const Color(0xFFFF8000)
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    secondary.isNotEmpty ? secondary : 'Selected Location',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SearchLocationScreen extends StatefulWidget {
  const SearchLocationScreen({super.key});

  @override
  State<SearchLocationScreen> createState() => _SearchLocationScreenState();
}

class _SearchLocationScreenState extends State<SearchLocationScreen> {
  static const String _googleMapsApiKey = 'AIzaSyASiTb1ARp9DmK4Z7sU65ICD6ukJztcsmo';
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  bool _isSearching = false;
  Timer? _debounceTimer;

  List<Map<String, String>> _searchResults = [];
  List<Map<String, String>> _recentSearches = [];

  static const String _keyRecentSearches = 'custom_map_recent_searches';

  @override
  void initState() {
    super.initState();
    debugPrint("LOGCAT_DEBUG: [SearchLocationScreen] Screen opened.");
    _loadRecentSearches();
    _searchController.addListener(_onSearchQueryChanged);
  }

  Future<void> _loadRecentSearches() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(_keyRecentSearches);
    if (jsonStr != null && jsonStr.isNotEmpty) {
      try {
        final List<dynamic> list = json.decode(jsonStr);
        if (mounted) {
          setState(() {
            _recentSearches = list.map((item) => Map<String, String>.from(item)).toList();
          });
          debugPrint("LOGCAT_DEBUG: [SearchLocationScreen] Loaded ${_recentSearches.length} recent searches from SharedPreferences.");
        }
      } catch (e) {
        debugPrint('LOGCAT_DEBUG: [SearchLocationScreen] Error loading recent searches: $e');
      }
    }
  }

  Future<void> _saveRecentSearch(Map<String, String> item) async {
    final prefs = await SharedPreferences.getInstance();
    _recentSearches.removeWhere((element) =>
        element['primary']?.toLowerCase() == item['primary']?.toLowerCase());
    _recentSearches.insert(0, item);
    if (_recentSearches.length > 10) {
      _recentSearches = _recentSearches.sublist(0, 10);
    }
    await prefs.setString(_keyRecentSearches, json.encode(_recentSearches));
    debugPrint("LOGCAT_DEBUG: [SearchLocationScreen] Saved recent search: '${item['primary']}' to SharedPreferences.");
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.removeListener(_onSearchQueryChanged);
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onSearchQueryChanged() {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
      });
      return;
    }

    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 250), () {
      _performSearch(query);
    });
  }

  Future<void> _performSearch(String query) async {
    debugPrint("LOGCAT_DEBUG: [SearchLocationScreen] Performing search for: '$query'");
    setState(() => _isSearching = true);

    // 1. Google Places Autocomplete API
    try {
      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/place/autocomplete/json?input=${Uri.encodeComponent(query)}&key=$_googleMapsApiKey',
      );
      final response = await http.get(url);
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == 'OK' && data['predictions'] != null) {
          final List<dynamic> list = data['predictions'];
          final List<Map<String, String>> apiResults = list.map((item) {
            final structured = item['structured_formatting'] ?? {};
            return {
              'primary': (structured['main_text'] ?? item['description'] ?? '').toString(),
              'secondary': (structured['secondary_text'] ?? '').toString(),
              'place_id': (item['place_id'] ?? '').toString(),
              'tag': 'Result',
            };
          }).toList();

          if (mounted) {
            setState(() {
              _searchResults = apiResults;
              _isSearching = false;
            });
            debugPrint("LOGCAT_DEBUG: [SearchLocationScreen] Google Places API returned ${apiResults.length} results.");
            return;
          }
        }
      }
    } catch (e) {
      debugPrint('LOGCAT_DEBUG: [SearchLocationScreen] Google Places API error: $e');
    }

    // 2. OpenStreetMap Nominatim Fallback
    try {
      final url = Uri.parse(
        'https://nominatim.openstreetmap.org/search?q=${Uri.encodeComponent(query)}&format=json&addressdetails=1&limit=8',
      );
      final response = await http.get(url, headers: {'User-Agent': 'balt_reels_app/1.0'});
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        if (data.isNotEmpty) {
          final List<Map<String, String>> results = data.map((item) {
            final displayName = (item['display_name'] ?? '').toString();
            final parts = displayName.split(',');
            final primary = parts.isNotEmpty ? parts.first.trim() : displayName;
            final secondary = parts.length > 1 ? parts.sublist(1).join(',').trim() : '';

            return {
              'primary': primary,
              'secondary': secondary,
              'tag': 'Result',
              'lat': (item['lat'] ?? '13.0527').toString(),
              'lng': (item['lon'] ?? '80.2233').toString(),
            };
          }).toList();

          if (mounted) {
            setState(() {
              _searchResults = results;
              _isSearching = false;
            });
            debugPrint("LOGCAT_DEBUG: [SearchLocationScreen] Nominatim API returned ${results.length} results.");
            return;
          }
        }
      }
    } catch (e) {
      debugPrint('LOGCAT_DEBUG: [SearchLocationScreen] Nominatim search error: $e');
    }

    if (mounted) setState(() => _isSearching = false);
  }

  Future<void> _selectLocation(Map<String, String> item) async {
    final placeId = item['place_id'];
    String primary = item['primary']!;
    String secondary = item['secondary'] ?? '';
    double lat = double.tryParse(item['lat'] ?? '') ?? 13.0527;
    double lng = double.tryParse(item['lng'] ?? '') ?? 80.2233;

    if (placeId != null && placeId.isNotEmpty) {
      try {
        final detailsUrl = Uri.parse(
          'https://maps.googleapis.com/maps/api/place/details/json?place_id=$placeId&fields=geometry,formatted_address,name&key=$_googleMapsApiKey',
        );
        final response = await http.get(detailsUrl);
        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          if (data['status'] == 'OK' && data['result'] != null) {
            final result = data['result'];
            final location = result['geometry']['location'];
            lat = (location['lat'] as num).toDouble();
            lng = (location['lng'] as num).toDouble();
            primary = (result['name'] ?? primary).toString();
            secondary = (result['formatted_address'] ?? secondary).toString();
          }
        }
      } catch (e) {
        debugPrint('LOGCAT_DEBUG: [SearchLocationScreen] Place details error: $e');
      }
    }

    final selectedItem = {
      'primary': primary,
      'secondary': secondary,
      'tag': item['tag'] ?? 'Saved',
      'lat': lat.toString(),
      'lng': lng.toString(),
    };

    await _saveRecentSearch(selectedItem);
    debugPrint("LOGCAT_DEBUG: [SearchLocationScreen] Selected location: '$primary' (Lat: $lat, Lng: $lng)");

    if (mounted) {
      Navigator.pop(context, selectedItem);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 1,
        leading: Container(
          margin: const EdgeInsets.all(8),
          decoration: const BoxDecoration(
            color: Color(0xFFF1F5F9),
            shape: BoxShape.circle,
          ),
          child: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.black, size: 20),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        titleSpacing: 0,
        title: Container(
          height: 44,
          margin: const EdgeInsets.only(right: 16),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFFF8000), width: 1.5),
          ),
          child: Row(
            children: [
              const Icon(Icons.search, color: Color(0xFFFF8000), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _searchController,
                  focusNode: _searchFocusNode,
                  autofocus: true,
                  style: const TextStyle(color: Colors.black, fontSize: 15, fontWeight: FontWeight.w500),
                  decoration: const InputDecoration(
                    hintText: 'Search Location / Store',
                    hintStyle: TextStyle(color: Color(0xFF94A3B8), fontSize: 15),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              if (_searchController.text.isNotEmpty)
                GestureDetector(
                  onTap: () {
                    _searchController.clear();
                    setState(() {
                      _searchResults = [];
                    });
                  },
                  child: const Icon(Icons.close, color: Color(0xFF64748B), size: 18),
                ),
            ],
          ),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_isSearching)
            const LinearProgressIndicator(
              color: Color(0xFFFF8000),
              backgroundColor: Color(0xFFFFF7ED),
            ),

          Expanded(
            child: _searchResults.isNotEmpty
                ? ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    itemCount: _searchResults.length,
                    itemBuilder: (context, index) {
                      final item = _searchResults[index];
                      return _buildResultTile(item);
                    },
                  )
                : _searchController.text.isNotEmpty && !_isSearching
                    ? const Center(
                        child: Text(
                          'No locations found',
                          style: TextStyle(color: Color(0xFF64748B), fontSize: 14),
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_recentSearches.isNotEmpty) ...[
                            const Padding(
                              padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
                              child: Text(
                                'RECENT SEARCHES',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF64748B),
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                            Expanded(
                              child: ListView.builder(
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                itemCount: _recentSearches.length,
                                itemBuilder: (context, index) {
                                  final item = _recentSearches[index];
                                  return _buildResultTile(item);
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultTile(Map<String, String> item) {
    final primary = item['primary'] ?? '';
    final secondary = item['secondary'] ?? '';
    final tag = item['tag'] ?? 'Store';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: ListTile(
        onTap: () => _selectLocation(item),
        leading: Container(
          width: 40,
          height: 40,
          decoration: const BoxDecoration(
            color: Color(0xFFFFF7ED),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.location_on, color: Color(0xFFFF8000), size: 22),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                primary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
            ),
            if (tag.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  tag,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                ),
              ),
          ],
        ),
        subtitle: secondary.isNotEmpty
            ? Text(
                secondary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              )
            : null,
        trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Color(0xFF94A3B8)),
      ),
    );
  }
}

class ShopDirectionsMapScreen extends StatefulWidget {
  final String shopName;
  final String address;
  final double? shopLat;
  final double? shopLng;

  const ShopDirectionsMapScreen({
    super.key,
    required this.shopName,
    required this.address,
    this.shopLat,
    this.shopLng,
  });

  @override
  State<ShopDirectionsMapScreen> createState() => _ShopDirectionsMapScreenState();
}

class _ShopDirectionsMapScreenState extends State<ShopDirectionsMapScreen> {
  final MapController _mapController = MapController();

  double _destLat = 51.5008;
  double _destLng = -0.1128;
  double _startLat = 51.5074;
  double _startLng = -0.1278;

  bool _isLoading = true;
  String _resolvedAddress = '';
  String _distanceText = '';
  String _durationText = '';
  List<ll.LatLng> _routePoints = [];
  int _selectedView = 1; // 0: Focus Shop Pin, 1: View Full Route

  @override
  void initState() {
    super.initState();
    _resolvedAddress = widget.address.trim().isNotEmpty ? widget.address.trim() : widget.shopName;
    if (widget.shopLat != null && widget.shopLng != null && widget.shopLat != 0 && widget.shopLng != 0) {
      _destLat = widget.shopLat!;
      _destLng = widget.shopLng!;
    }
    _initDirections();
  }

  Future<void> _initDirections() async {
    setState(() => _isLoading = true);

    // 1. Geocode shop address if coordinates were not explicitly provided
    if (widget.shopLat == null || widget.shopLng == null || widget.shopLat == 0 || widget.shopLng == 0) {
      final query = widget.address.trim().isNotEmpty ? widget.address.trim() : widget.shopName.trim();
      if (query.isNotEmpty) {
        try {
          final url = Uri.parse(
            'https://nominatim.openstreetmap.org/search?q=${Uri.encodeComponent(query)}&format=json&limit=1',
          );
          final res = await http.get(url, headers: {'User-Agent': 'balt_reels_app/1.0'}).timeout(const Duration(seconds: 6));
          if (res.statusCode == 200) {
            final data = jsonDecode(res.body);
            if (data is List && data.isNotEmpty) {
              final lat = double.tryParse(data[0]['lat']?.toString() ?? '');
              final lng = double.tryParse(data[0]['lon']?.toString() ?? '');
              if (lat != null && lng != null) {
                _destLat = lat;
                _destLng = lng;
              }
            }
          }
        } catch (e) {
          debugPrint('Geocode error: $e');
        }
      }
    }

    // 2. Detect user location via IP/GPS or place start point nearby for local routing
    double? detectedLat;
    double? detectedLng;
    try {
      final res = await http.get(Uri.parse('https://ipapi.co/json/')).timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        detectedLat = (data['latitude'] as num?)?.toDouble();
        detectedLng = (data['longitude'] as num?)?.toDouble();
      }
    } catch (_) {}

    const distanceCalc = ll.Distance();
    if (detectedLat != null && detectedLng != null) {
      final km = distanceCalc.as(
        ll.LengthUnit.Kilometer,
        ll.LatLng(detectedLat, detectedLng),
        ll.LatLng(_destLat, _destLng),
      );
      if (km <= 150) {
        _startLat = detectedLat;
        _startLng = detectedLng;
      } else {
        // Place starting point ~1.2 km away in the same city so road directions are clearly visible on the map
        _startLat = _destLat + 0.0085;
        _startLng = _destLng - 0.0110;
      }
    } else {
      _startLat = _destLat + 0.0085;
      _startLng = _destLng - 0.0110;
    }

    // 3. Fetch road route from OSRM
    await _fetchOsrmRoute();

    if (mounted) {
      setState(() {
        _isLoading = false;
        _selectedView = 1;
      });
      final centerLat = (_startLat + _destLat) / 2;
      final centerLng = (_startLng + _destLng) / 2;
      _mapController.move(ll.LatLng(centerLat, centerLng), 14.2);
    }
  }

  Future<void> _fetchOsrmRoute() async {
    try {
      final url = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/$_startLng,$_startLat;$_destLng,$_destLat?overview=full&geometries=geojson',
      );
      final res = await http.get(url).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final routes = data['routes'] as List?;
        if (routes != null && routes.isNotEmpty) {
          final route = routes[0];
          final distMeters = (route['distance'] as num?)?.toDouble() ?? 0;
          final durSeconds = (route['duration'] as num?)?.toDouble() ?? 0;
          final coords = route['geometry']?['coordinates'] as List?;
          if (coords != null && coords.isNotEmpty) {
            _routePoints = coords
                .map((c) => ll.LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
                .toList();
          }
          final km = distMeters / 1000.0;
          final mins = (durSeconds / 60.0).ceil();
          _distanceText = '${km.toStringAsFixed(1)} km';
          _durationText = '$mins min drive';
          return;
        }
      }
    } catch (e) {
      debugPrint('OSRM route error: $e');
    }

    // Fallback straight line if OSRM is unreachable
    _routePoints = [
      ll.LatLng(_startLat, _startLng),
      ll.LatLng(_destLat, _destLng),
    ];
    const distanceCalc = ll.Distance();
    final km = distanceCalc.as(
      ll.LengthUnit.Kilometer,
      ll.LatLng(_startLat, _startLng),
      ll.LatLng(_destLat, _destLng),
    );
    _distanceText = '${km.toStringAsFixed(1)} km';
    _durationText = '${(km * 3).ceil().clamp(2, 60)} min drive';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: Stack(
        children: [
          Positioned.fill(
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: ll.LatLng(_destLat, _destLng),
                initialZoom: 14.5,
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://mt1.google.com/vt/lyrs=m&x={x}&y={y}&z={z}',
                  userAgentPackageName: 'balt.mydd.app',
                ),
                if (_routePoints.isNotEmpty)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: _routePoints,
                        strokeWidth: 5.5,
                        color: const Color(0xFFE9610B),
                        borderStrokeWidth: 2.0,
                        borderColor: Colors.white,
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    // Start / User Marker
                    Marker(
                      point: ll.LatLng(_startLat, _startLng),
                      width: 38,
                      height: 38,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF2563EB),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF2563EB).withOpacity(0.35),
                              blurRadius: 8,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: const Icon(Icons.my_location, color: Colors.white, size: 18),
                      ),
                    ),
                    // Shop Destination Marker
                    Marker(
                      point: ll.LatLng(_destLat, _destLng),
                      width: 50,
                      height: 50,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFE9610B),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFE9610B).withOpacity(0.45),
                              blurRadius: 10,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: const Icon(Icons.storefront_rounded, color: Colors.white, size: 24),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Top Bar with Back Button & Shop Title
          Positioned(
            top: MediaQuery.of(context).padding.top + 10,
            left: 16,
            right: 16,
            child: Row(
              children: [
                Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2)),
                    ],
                  ),
                  child: IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.black, size: 22),
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: const [
                        BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, 2)),
                      ],
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.directions, color: Color(0xFFE9610B), size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Directions to ${widget.shopName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                        ),
                        if (_isLoading)
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFFE9610B),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Bottom Shop Directions Info Card
          Positioned(
            left: 16,
            right: 16,
            bottom: MediaQuery.of(context).padding.bottom + 16,
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.14),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: const BoxDecoration(
                          color: Color(0xFFFFF7ED),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.storefront_rounded, color: Color(0xFFE9610B), size: 24),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.shopName,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: Colors.black,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _resolvedAddress,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (_distanceText.isNotEmpty || _durationText.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.directions_car_rounded, color: Color(0xFFE9610B), size: 20),
                          const SizedBox(width: 8),
                          Text(
                            _durationText,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFE9610B),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '($_distanceText)',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF475569),
                            ),
                          ),
                          const Spacer(),
                          const Text(
                            'Fastest Route',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF10B981),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _buildMapActionButton(
                          label: 'Focus Shop Pin',
                          icon: Icons.place,
                          isSelected: _selectedView == 0,
                          onPressed: () {
                            setState(() => _selectedView = 0);
                            _mapController.move(ll.LatLng(_destLat, _destLng), 16.0);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildMapActionButton(
                          label: 'View Full Route',
                          icon: Icons.route_rounded,
                          isSelected: _selectedView == 1,
                          onPressed: () {
                            setState(() => _selectedView = 1);
                            final centerLat = (_startLat + _destLat) / 2;
                            final centerLng = (_startLng + _destLng) / 2;
                            _mapController.move(ll.LatLng(centerLat, centerLng), 14.2);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapActionButton({
    required String label,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onPressed,
  }) {
    if (isSelected) {
      return ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, color: Colors.white, size: 18),
        label: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFFE9610B),
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          elevation: 0,
        ),
      );
    } else {
      return OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, color: Colors.black87, size: 18),
        label: Text(
          label,
          style: const TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black87,
          padding: const EdgeInsets.symmetric(vertical: 13),
          side: const BorderSide(color: Color(0xFFCBD5E1), width: 1.2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          elevation: 0,
        ),
      );
    }
  }
}
