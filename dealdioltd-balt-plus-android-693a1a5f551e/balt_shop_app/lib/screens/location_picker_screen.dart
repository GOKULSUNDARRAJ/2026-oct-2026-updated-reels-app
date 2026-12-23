import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../api_config.dart';
import '../brand_profile_screen.dart';

class _DetectedUserLocation {
  final double lat;
  final double lng;
  final String? suburb;
  final String? city;
  final String? region;
  final String? country;
  final String source;

  const _DetectedUserLocation({
    required this.lat,
    required this.lng,
    this.suburb,
    this.city,
    this.region,
    this.country,
    required this.source,
  });

  String get displayLabel {
    final parts = <String>[
      if (city != null && city!.trim().isNotEmpty) city!.trim(),
      if (region != null && region!.trim().isNotEmpty && region!.trim().toLowerCase() != city?.trim().toLowerCase())
        region!.trim(),
    ];
    if (parts.isNotEmpty) return parts.join(', ');
    if (country != null && country!.trim().isNotEmpty) return country!.trim();
    return 'Your Current Location';
  }
}

Future<Map<String, String>?> reverseGeocodeCoordinates(
  double lat,
  double lng, {
  String? googleApiKey,
}) async {
  // 1. OpenStreetMap Nominatim (detailed suburb/road/city/state/country)
  try {
    final rev = await http
        .get(
          Uri.parse(
            'https://nominatim.openstreetmap.org/reverse?lat=$lat&lon=$lng&format=json&zoom=18&addressdetails=1',
          ),
          headers: {'User-Agent': 'BaltReelsApp/1.0'},
        )
        .timeout(const Duration(seconds: 4));
    if (rev.statusCode == 200) {
      final d = jsonDecode(rev.body);
      if (d is Map) {
        final addr = d['address'] is Map ? Map<String, dynamic>.from(d['address']) : <String, dynamic>{};
        final road = (addr['road'] ?? addr['pedestrian'] ?? addr['amenity'] ?? addr['building'] ?? '').toString().trim();
        final suburb = (addr['suburb'] ?? addr['neighbourhood'] ?? addr['quarter'] ?? addr['city_district'] ?? addr['village'] ?? '').toString().trim();
        final city = (addr['city'] ?? addr['town'] ?? addr['municipality'] ?? addr['state_district'] ?? addr['county'] ?? '').toString().trim();
        final region = (addr['state'] ?? '').toString().trim();
        final country = (addr['country'] ?? '').toString().trim();
        final displayName = (d['display_name'] ?? '').toString().trim();

        final primaryParts = <String>[];
        if (suburb.isNotEmpty) {
          primaryParts.add(suburb);
        } else if (road.isNotEmpty) {
          primaryParts.add(road);
        }
        if (city.isNotEmpty &&
            !primaryParts.any((p) => p.toLowerCase() == city.toLowerCase())) {
          primaryParts.add(city);
        }
        if (primaryParts.isEmpty && region.isNotEmpty) primaryParts.add(region);
        if (primaryParts.isEmpty && country.isNotEmpty) primaryParts.add(country);

        final primary = primaryParts.isNotEmpty
            ? primaryParts.join(', ')
            : (displayName.isNotEmpty ? displayName.split(',').take(2).join(', ').trim() : '');
        final secondary = [
          if (city.isNotEmpty && !primary.toLowerCase().contains(city.toLowerCase())) city,
          if (region.isNotEmpty && !primary.toLowerCase().contains(region.toLowerCase())) region,
          if (country.isNotEmpty) country,
        ].join(', ');

        if (primary.isNotEmpty) {
          return {
            'primary': primary,
            'secondary': secondary,
            'fullAddress': displayName.isNotEmpty ? displayName : (secondary.isNotEmpty ? '$primary, $secondary' : primary),
            'suburb': suburb,
            'city': city,
            'region': region,
            'country': country,
          };
        }
      }
    }
  } catch (_) {}

  // 2. Google Geocoding fallback
  if (googleApiKey != null && googleApiKey.isNotEmpty) {
    try {
      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/geocode/json?latlng=$lat,$lng&key=$googleApiKey',
      );
      final res = await http.get(url).timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final d = jsonDecode(res.body);
        if (d is Map && d['results'] is List && (d['results'] as List).isNotEmpty) {
          final first = (d['results'] as List).first;
          final formatted = (first['formatted_address'] ?? '').toString().trim();
          if (formatted.isNotEmpty) {
            final parts = formatted.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
            final primary = parts.take(2).join(', ');
            final secondary = parts.skip(2).join(', ');
            return {
              'primary': primary,
              'secondary': secondary,
              'fullAddress': formatted,
              'suburb': parts.isNotEmpty ? parts.first : '',
              'city': parts.length > 1 ? parts[1] : '',
              'region': parts.length > 2 ? parts[2] : '',
              'country': parts.isNotEmpty ? parts.last : '',
            };
          }
        }
      }
    } catch (_) {}
  }

  return null;
}

/// Dynamically builds nearby/recent/shop location chips for Publish Reel & Publish Post screens.
Future<List<String>> loadDynamicLocationSuggestions({String? currentSelected}) async {
  final List<String> suggestions = <String>[];
  final Set<String> seen = <String>{};

  void addUnique(String? raw) {
    final v = (raw ?? '').trim();
    if (v.isEmpty) return;
    final lower = v.toLowerCase();
    if (lower == 'selected pin location' ||
        lower == 'current location' ||
        lower == 'your current location' ||
        lower == 'shop location on map') {
      return;
    }
    if (seen.add(lower)) {
      suggestions.add(v);
    }
  }

  // 1. Currently selected location stays first
  addUnique(currentSelected);

  SharedPreferences? prefs;
  try {
    prefs = await SharedPreferences.getInstance();
  } catch (_) {}

  // 2. Last selected publish location & shop saved address from SharedPreferences
  if (prefs != null) {
    addUnique(prefs.getString('last_selected_publish_location'));
    addUnique(prefs.getString('userLocation'));
    addUnique(prefs.getString('shopLocation'));
    addUnique(prefs.getString('shopAddress'));
    addUnique(prefs.getString('user_selected_city'));

    // 3. Recent map searches chosen by this shop
    final recentJson = prefs.getString('custom_map_recent_searches');
    if (recentJson != null && recentJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(recentJson);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              final primary = (item['primary'] ?? '').toString().trim();
              final secondary = (item['secondary'] ?? '').toString().trim();
              if (primary.isEmpty) continue;
              // Skip old synthetic seed entries
              final pLower = primary.toLowerCase();
              if (pLower.startsWith('balt rewards') ||
                  pLower.startsWith('balt express') ||
                  pLower.startsWith('balt superstore')) {
                continue;
              }
              addUnique(primary);
              if (secondary.isNotEmpty && !primary.toLowerCase().contains(secondary.split(',').first.trim().toLowerCase())) {
                final shortSec = secondary.split(',').take(2).map((s) => s.trim()).where((s) => s.isNotEmpty).join(', ');
                if (shortSec.isNotEmpty) {
                  addUnique('$primary, $shortSec');
                }
              }
              if (suggestions.length >= 6) break;
            }
          }
        }
      } catch (_) {}
    }
  }

  // 4. Live GPS / IP geolocation + Nominatim suburb/city/state/country
  try {
    final detected = await _detectRealUserLocation();
    if (detected != null) {
      String suburb = (detected.suburb ?? '').trim();
      String city = (detected.city ?? '').trim();
      String region = (detected.region ?? '').trim();
      String country = (detected.country ?? '').trim();

      // Enrich with Nominatim suburb/neighborhood if missing
      if (suburb.isEmpty) {
        final rev = await reverseGeocodeCoordinates(detected.lat, detected.lng);
        if (rev != null) {
          if ((rev['suburb'] ?? '').isNotEmpty) suburb = rev['suburb']!;
          if (city.isEmpty && (rev['city'] ?? '').isNotEmpty) city = rev['city']!;
          if (region.isEmpty && (rev['region'] ?? '').isNotEmpty) region = rev['region']!;
          if (country.isEmpty && (rev['country'] ?? '').isNotEmpty) country = rev['country']!;
        }
      }

      if (suburb.isNotEmpty && city.isNotEmpty && suburb.toLowerCase() != city.toLowerCase()) {
        addUnique('$suburb, $city');
      } else if (suburb.isNotEmpty) {
        addUnique(suburb);
      }
      if (city.isNotEmpty && region.isNotEmpty && city.toLowerCase() != region.toLowerCase()) {
        addUnique('$city, $region');
      }
      if (city.isNotEmpty && country.isNotEmpty) {
        addUnique('$city, $country');
      } else if (city.isNotEmpty) {
        addUnique(city);
      }
    }
  } catch (_) {}

  // 5. Logged-in shop's live address from backend restaurants list (if still sparse)
  if (prefs != null && suggestions.length < 4) {
    try {
      final myUserId = prefs.getInt('userId');
      final myShopName = (prefs.getString('userName') ?? prefs.getString('username') ?? '').trim().toLowerCase();
      if (myUserId != null || myShopName.isNotEmpty) {
        final res = await http
            .get(Uri.parse('${ApiConfig.baseUrl}/auth/restaurants'))
            .timeout(const Duration(seconds: 4));
        if (res.statusCode == 200) {
          final decoded = jsonDecode(res.body);
          if (decoded is List) {
            for (final item in decoded) {
              if (item is! Map) continue;
              final id = item['id'];
              final uname = (item['username'] ?? item['name'] ?? '').toString().trim().toLowerCase();
              final bool isMe = (myUserId != null && id == myUserId) ||
                  (myShopName.isNotEmpty && uname == myShopName);
              if (isMe) {
                final addr = (item['address'] ?? '').toString().trim();
                final loc = (item['location'] ?? '').toString().trim();
                addUnique(loc);
                if (addr.isNotEmpty) {
                  final shortAddr = addr.split(',').take(2).map((s) => s.trim()).where((s) => s.isNotEmpty).join(', ');
                  addUnique(shortAddr);
                }
                break;
              }
            }
          }
        }
      }
    } catch (_) {}
  }

  return suggestions.take(8).toList();
}

const MethodChannel _deviceLocationChannel = MethodChannel('balt_device_location');

Future<_DetectedUserLocation?> _detectRealUserLocation() async {
  // 1. Try real device GPS via Android LocationManager (when permission is granted)
  try {
    final raw = await _deviceLocationChannel
        .invokeMethod<dynamic>('getLastKnownLocation')
        .timeout(const Duration(seconds: 2));
    if (raw is Map) {
      final lat = (raw['lat'] as num?)?.toDouble();
      final lng = (raw['lng'] as num?)?.toDouble();
      if (lat != null && lng != null && !(lat == 0 && lng == 0)) {
        String? city;
        String? region;
        String? country;
        try {
          final rev = await http
              .get(
                Uri.parse('https://nominatim.openstreetmap.org/reverse?lat=$lat&lon=$lng&format=json&zoom=10'),
                headers: {'User-Agent': 'BaltReelsApp/1.0'},
              )
              .timeout(const Duration(seconds: 3));
          if (rev.statusCode == 200) {
            final d = jsonDecode(rev.body);
            final addr = d is Map ? d['address'] : null;
            if (addr is Map) {
              city = (addr['city'] ?? addr['town'] ?? addr['suburb'] ?? addr['state_district'])?.toString();
              region = addr['state']?.toString();
              country = addr['country']?.toString();
            }
          }
        } catch (_) {}

        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setDouble('smart_reels_user_lat', lat);
          await prefs.setDouble('smart_reels_user_lng', lng);
        } catch (_) {}

        return _DetectedUserLocation(
          lat: lat,
          lng: lng,
          city: city,
          region: region,
          country: country,
          source: 'gps',
        );
      }
    }
  } catch (_) {}

  // 2. IP Geolocation: ipwho.is (fast, high quota)
  try {
    final res = await http.get(Uri.parse('https://ipwho.is/')).timeout(const Duration(seconds: 4));
    if (res.statusCode == 200) {
      final d = jsonDecode(res.body);
      if (d is Map && d['success'] == true && d['latitude'] != null && d['longitude'] != null) {
        final lat = (d['latitude'] as num).toDouble();
        final lng = (d['longitude'] as num).toDouble();
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setDouble('smart_reels_user_lat', lat);
          await prefs.setDouble('smart_reels_user_lng', lng);
        } catch (_) {}
        return _DetectedUserLocation(
          lat: lat,
          lng: lng,
          city: d['city']?.toString(),
          region: d['region']?.toString(),
          country: d['country']?.toString(),
          source: 'ipwho.is',
        );
      }
    }
  } catch (_) {}

  // 3. Fallback IP Geolocation: ipapi.co
  try {
    final res = await http.get(Uri.parse('https://ipapi.co/json/')).timeout(const Duration(seconds: 4));
    if (res.statusCode == 200) {
      final d = jsonDecode(res.body);
      if (d is Map && d['latitude'] != null && d['longitude'] != null) {
        final lat = (d['latitude'] as num).toDouble();
        final lng = (d['longitude'] as num).toDouble();
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setDouble('smart_reels_user_lat', lat);
          await prefs.setDouble('smart_reels_user_lng', lng);
        } catch (_) {}
        return _DetectedUserLocation(
          lat: lat,
          lng: lng,
          city: d['city']?.toString(),
          region: d['region']?.toString(),
          country: d['country_name']?.toString(),
          source: 'ipapi.co',
        );
      }
    }
  } catch (_) {}

  // 4. Fallback IP Geolocation: ip-api.com
  try {
    final res = await http.get(Uri.parse('http://ip-api.com/json/')).timeout(const Duration(seconds: 4));
    if (res.statusCode == 200) {
      final d = jsonDecode(res.body);
      if (d is Map && d['lat'] != null && d['lon'] != null) {
        final lat = (d['lat'] as num).toDouble();
        final lng = (d['lon'] as num).toDouble();
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setDouble('smart_reels_user_lat', lat);
          await prefs.setDouble('smart_reels_user_lng', lng);
        } catch (_) {}
        return _DetectedUserLocation(
          lat: lat,
          lng: lng,
          city: d['city']?.toString(),
          region: d['regionName']?.toString(),
          country: d['country']?.toString(),
          source: 'ip-api.com',
        );
      }
    }
  } catch (_) {}

  // 5. Fallback: previously saved user GPS/IP location in SharedPreferences
  try {
    final prefs = await SharedPreferences.getInstance();
    final savedLat = prefs.getDouble('smart_reels_user_lat');
    final savedLng = prefs.getDouble('smart_reels_user_lng');
    final savedCity = prefs.getString('user_selected_city');
    if (savedLat != null && savedLng != null && !(savedLat == 0 && savedLng == 0)) {
      return _DetectedUserLocation(
        lat: savedLat,
        lng: savedLng,
        city: savedCity,
        source: 'prefs',
      );
    }
  } catch (_) {}

  return null;
}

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
  double? _gpsLat;
  double? _gpsLng;
  String _addressText = "Lakshmi Towers, Director's Colony, Kodambakkam, Chennai, Tamil Nadu";
  String _selectedPlaceName = 'Lakshmi Towers';
  bool _isLoading = false;
  bool _isResolvingPin = false;
  bool _isLoadingShops = true;
  int _selectedRecentIndex = 0;
  bool _mapReady = false;

  List<Map<String, dynamic>> _availableShops = [];
  Map<String, dynamic>? _selectedShop;

  List<Map<String, String>> _recentSearches = [];
  static const String _keyRecentSearches = 'custom_map_recent_searches';

  @override
  void initState() {
    super.initState();
    if (widget.initialCity.trim().isNotEmpty) {
      _selectedPlaceName = widget.initialCity.trim();
    }
    debugPrint("LOGCAT_DEBUG: [BaltMap] Map screen opened. Initial City: ${widget.initialCity}");
    _loadRecentSearches();
    _autoDetectGpsLocation();
    _fetchAvailableShops();
  }

  Future<void> _fetchAvailableShops() async {
    if (mounted) setState(() => _isLoadingShops = true);
    try {
      final response = await http
          .get(Uri.parse('${ApiConfig.baseUrl}/auth/restaurants'))
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final List<dynamic> rawList = decoded is List ? decoded : [];
        final List<Map<String, dynamic>> parsedShops = [];

        for (final item in rawList) {
          if (item is! Map) continue;
          final map = Map<String, dynamic>.from(item);
          final name = (map['username'] ?? map['name'] ?? '').toString().trim();
          if (name.isEmpty) continue;

          double? lat = (map['latitude'] is num)
              ? (map['latitude'] as num).toDouble()
              : double.tryParse((map['latitude'] ?? map['lat'] ?? '').toString());
          double? lng = (map['longitude'] is num)
              ? (map['longitude'] as num).toDouble()
              : double.tryParse((map['longitude'] ?? map['lng'] ?? '').toString());

          final address = (map['address'] ?? '').toString().trim();
          final location = (map['location'] ?? '').toString().trim();
          final displayAddr = address.isNotEmpty
              ? address
              : (location.isNotEmpty ? location : 'Shop location on map');

          // Fallback geocode via Nominatim if a shop has an address but no saved coordinates
          if ((lat == null || lng == null || (lat == 0 && lng == 0)) &&
              (address.isNotEmpty || location.isNotEmpty)) {
            final geo = await _geocodeQuery(address.isNotEmpty ? address : location);
            if (geo != null) {
              lat = geo.latitude;
              lng = geo.longitude;
            }
          }

          if (lat != null && lng != null && !(lat == 0 && lng == 0)) {
            parsedShops.add({
              'id': map['id'],
              'name': name,
              'logo': (map['userPhoto'] ?? map['logo'] ?? '').toString().trim(),
              'cover': (map['coverImage'] ?? map['cover'] ?? '').toString().trim(),
              'category': (map['category'] ?? 'Restaurant & Shop').toString().trim(),
              'bio': (map['bio'] ?? '').toString().trim(),
              'phone': (map['phoneNumber'] ?? map['phone'] ?? '').toString().trim(),
              'website': (map['website'] ?? '').toString().trim(),
              'email': (map['email'] ?? '').toString().trim(),
              'address': displayAddr,
              'lat': lat,
              'lng': lng,
            });
          }
        }

        if (mounted) {
          setState(() {
            _availableShops = parsedShops;
            _isLoadingShops = false;
          });
        }
        debugPrint("LOGCAT_DEBUG: [BaltMap] Loaded ${parsedShops.length} available shops with coordinates.");
        return;
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [BaltMap] Error fetching available shops: $e");
    }
    if (mounted) setState(() => _isLoadingShops = false);
  }

  Future<ll.LatLng?> _geocodeQuery(String query) async {
    try {
      final url = Uri.parse(
        'https://nominatim.openstreetmap.org/search?q=${Uri.encodeComponent(query)}&format=json&limit=1',
      );
      final res = await http
          .get(url, headers: {'User-Agent': 'BaltReelsApp/1.0'})
          .timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body);
        if (list is List && list.isNotEmpty) {
          final lat = double.tryParse(list[0]['lat']?.toString() ?? '');
          final lng = double.tryParse(list[0]['lon']?.toString() ?? '');
          if (lat != null && lng != null) return ll.LatLng(lat, lng);
        }
      }
    } catch (_) {}
    return null;
  }

  void _fitMapToAllShops() {
    if (!mounted || !_mapReady || _availableShops.isEmpty) return;
    if (_availableShops.length == 1) {
      final s = _availableShops.first;
      _mapController.move(
        ll.LatLng((s['lat'] as double) - 0.004, s['lng'] as double),
        14.0,
      );
      return;
    }
    double minLat = 90, maxLat = -90, minLng = 180, maxLng = -180;
    for (final s in _availableShops) {
      final lat = s['lat'] as double;
      final lng = s['lng'] as double;
      if (lat < minLat) minLat = lat;
      if (lat > maxLat) maxLat = lat;
      if (lng < minLng) minLng = lng;
      if (lng > maxLng) maxLng = lng;
    }
    final latSpan = (maxLat - minLat).abs();
    final lngSpan = (maxLng - minLng).abs();
    final span = latSpan > lngSpan ? latSpan : lngSpan;
    double zoom = 13.0;
    if (span > 40) {
      zoom = 3.2;
    } else if (span > 15) {
      zoom = 4.8;
    } else if (span > 5) {
      zoom = 6.5;
    } else if (span > 1.5) {
      zoom = 8.5;
    } else if (span > 0.5) {
      zoom = 10.0;
    } else if (span > 0.15) {
      zoom = 10.6;
    } else if (span > 0.05) {
      zoom = 12.2;
    }
    // Shift camera slightly south so markers appear centered above the bottom sheet
    final centerLat = (minLat + maxLat) / 2 - (span > 0.02 ? span * 0.28 : 0.006);
    final centerLng = (minLng + maxLng) / 2;
    _mapController.move(ll.LatLng(centerLat, centerLng), zoom);
  }

  void _focusOnShop(Map<String, dynamic> shop) {
    final lat = shop['lat'] as double;
    final lng = shop['lng'] as double;
    setState(() {
      _selectedShop = shop;
      _selectedRecentIndex = -1;
      _userLat = lat;
      _userLng = lng;
      _selectedPlaceName = shop['name'].toString();
      _addressText = shop['address'].toString();
    });
    if (_mapReady) {
      // Slightly offset south so the shop pin sits centered in the visible upper map canvas above the bottom sheet
      _mapController.move(ll.LatLng(lat - 0.004, lng), 14.2);
    }
  }

  void _openShopProfile(Map<String, dynamic> shop) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => BrandProfileScreen(
          brandName: shop['name'].toString(),
          brandLogo: shop['logo'].toString(),
          bio: shop['bio'].toString(),
          category: shop['category'].toString(),
          phone: shop['phone'].toString(),
          website: shop['website'].toString(),
          email: shop['email'].toString(),
          coverImage: shop['cover'].toString(),
        ),
      ),
    );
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
      MaterialPageRoute(
        builder: (context) => SearchLocationScreen(availableShops: _availableShops),
      ),
    );

    if (result != null) {
      final primary = result['primary'] ?? '';
      final secondary = result['secondary'] ?? '';
      final lat = double.tryParse(result['lat'] ?? '') ?? _userLat;
      final lng = double.tryParse(result['lng'] ?? '') ?? _userLng;

      // Check if user selected one of the available shops in search
      final matchedShop = _availableShops.cast<Map<String, dynamic>?>().firstWhere(
        (s) => s != null && s['name'].toString().toLowerCase() == primary.trim().toLowerCase(),
        orElse: () => null,
      );
      if (matchedShop != null) {
        _focusOnShop(matchedShop);
        return;
      }

      final fullAddress = primary + (secondary.isNotEmpty ? ', $secondary' : '');

      await _saveRecentSearch({
        'primary': primary,
        'secondary': secondary,
        'tag': result['tag'] ?? 'Saved',
        'lat': lat.toString(),
        'lng': lng.toString(),
      });

      setState(() {
        _selectedShop = null;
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
    debugPrint("LOGCAT_DEBUG: [BaltMap] Auto-detecting user current location...");
    if (mounted) setState(() => _isLoading = true);
    try {
      final detected = await _detectRealUserLocation();
      if (mounted && detected != null) {
        final city = detected.city;
        final region = detected.region;
        final country = detected.country;
        final resolvedCity = (city != null && city.isNotEmpty) ? city : 'Current Location';
        final address = [
          if (region != null && region.isNotEmpty) region,
          if (country != null && country.isNotEmpty) country,
        ].join(', ');

        setState(() {
          _selectedShop = null;
          _selectedPlaceName = resolvedCity;
          _addressText = address.isNotEmpty ? '$resolvedCity, $address' : resolvedCity;
          _userLat = detected.lat;
          _userLng = detected.lng;
          _gpsLat = detected.lat;
          _gpsLng = detected.lng;
          _selectedRecentIndex = 0;
        });

        await _saveRecentSearch({
          'primary': resolvedCity,
          'secondary': address.isNotEmpty ? address : 'Current Location',
          'tag': 'GPS',
          'lat': _userLat.toString(),
          'lng': _userLng.toString(),
        });

        debugPrint("LOGCAT_DEBUG: [BaltMap] Location detected (${detected.source}): $resolvedCity (Lat: $_userLat, Lng: $_userLng)");
        if (_mapReady) {
          _mapController.move(ll.LatLng(_userLat - 0.006, _userLng), 13.5);
        }
      } else if (mounted && _mapReady) {
        _mapController.move(ll.LatLng(_userLat - 0.006, _userLng), 13.5);
      }
    } catch (e) {
      debugPrint("LOGCAT_DEBUG: [BaltMap] GPS detection error: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleMapTapPin(ll.LatLng point) async {
    debugPrint("LOGCAT_DEBUG: [BaltMap] Map tapped at Lat: ${point.latitude}, Lng: ${point.longitude}");
    final double targetLat = point.latitude;
    final double targetLng = point.longitude;
    setState(() {
      _selectedShop = null;
      _selectedRecentIndex = -1;
      _userLat = targetLat;
      _userLng = targetLng;
      _isResolvingPin = true;
      _selectedPlaceName = 'Finding pinned address...';
      _addressText = '${targetLat.toStringAsFixed(5)}, ${targetLng.toStringAsFixed(5)}';
    });
    if (_mapReady) {
      _mapController.move(ll.LatLng(targetLat - 0.003, targetLng), 14.5);
    }

    final resolved = await reverseGeocodeCoordinates(
      targetLat,
      targetLng,
      googleApiKey: _googleMapsApiKey,
    );
    if (!mounted || _userLat != targetLat || _userLng != targetLng) return;

    setState(() {
      _isResolvingPin = false;
      if (resolved != null && (resolved['primary'] ?? '').isNotEmpty) {
        _selectedPlaceName = resolved['primary']!;
        _addressText = (resolved['fullAddress'] ?? resolved['primary']!).trim();
      } else {
        _selectedPlaceName = '${targetLat.toStringAsFixed(4)}, ${targetLng.toStringAsFixed(4)}';
        _addressText = _selectedPlaceName;
      }
    });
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
                    initialCenter: ll.LatLng(_userLat - 0.006, _userLng),
                    initialZoom: 13.5,
                    onMapReady: () {
                      _mapReady = true;
                      _mapController.move(ll.LatLng(_userLat - 0.006, _userLng), 13.5);
                    },
                    onTap: (_, point) => _handleMapTapPin(point),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: 'https://mt1.google.com/vt/lyrs=m&x={x}&y={y}&z={z}',
                      userAgentPackageName: 'balt.mydd.app',
                    ),
                    if (_selectedShop == null)
                      CircleLayer(
                        circles: [
                          CircleMarker(
                            point: ll.LatLng(_userLat, _userLng),
                            radius: 90,
                            useRadiusInMeter: false,
                            color: const Color(0xFF64C382).withOpacity(0.28),
                            borderColor: const Color(0xFF4CAE6B),
                            borderStrokeWidth: 2,
                          ),
                        ],
                      ),
                    MarkerLayer(
                      markers: [
                        // User GPS dot (if detected)
                        if (_gpsLat != null && _gpsLng != null)
                          Marker(
                            point: ll.LatLng(_gpsLat!, _gpsLng!),
                            width: 24,
                            height: 24,
                            child: Container(
                              decoration: BoxDecoration(
                                color: const Color(0xFF2563EB),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 3),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF2563EB).withOpacity(0.4),
                                    blurRadius: 8,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        // User current / selected orange pin (always visible when browsing user location)
                        if (_selectedShop == null)
                          Marker(
                            point: ll.LatLng(_userLat, _userLng),
                            width: 44,
                            height: 44,
                            child: Container(
                              decoration: BoxDecoration(
                                color: const Color(0xFFEF0028),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 3),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFFEF0028).withOpacity(0.4),
                                    blurRadius: 10,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                              child: const Icon(Icons.location_on, color: Colors.white, size: 24),
                            ),
                          ),
                        // ALL AVAILABLE SHOPS MARKERS WITH LOGO & FLOATING NAME PILL
                        ..._availableShops.map((shop) {
                          final double sLat = shop['lat'] as double;
                          final double sLng = shop['lng'] as double;
                          final String sName = shop['name'].toString();
                          final String sLogo = shop['logo'].toString();
                          final bool isSelected = _selectedShop != null &&
                              _selectedShop!['id'] == shop['id'];
                          final bool hasLogo = sLogo.isNotEmpty && sLogo.startsWith('http');

                          return Marker(
                            point: ll.LatLng(sLat, sLng),
                            width: 132,
                            height: 78,
                            alignment: Alignment.center,
                            child: GestureDetector(
                              onTap: () => _focusOnShop(shop),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    width: isSelected ? 48 : 42,
                                    height: isSelected ? 48 : 42,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.white,
                                      border: Border.all(
                                        color: isSelected
                                            ? const Color(0xFFEF0028)
                                            : Colors.white,
                                        width: isSelected ? 3.2 : 2.5,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: isSelected
                                              ? const Color(0xFFEF0028).withOpacity(0.45)
                                              : Colors.black.withOpacity(0.28),
                                          blurRadius: isSelected ? 12 : 7,
                                          offset: const Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    child: ClipOval(
                                      child: hasLogo
                                          ? Image.network(
                                              sLogo,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) => Container(
                                                color: const Color(0xFFEF0028),
                                                child: const Icon(Icons.storefront_rounded,
                                                    color: Colors.white, size: 20),
                                              ),
                                            )
                                          : Container(
                                              color: const Color(0xFFEF0028),
                                              child: const Icon(Icons.storefront_rounded,
                                                  color: Colors.white, size: 20),
                                            ),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: isSelected ? const Color(0xFFEF0028) : Colors.white,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: isSelected
                                            ? const Color(0xFFEF0028)
                                            : const Color(0xFFE2E8F0),
                                        width: 1,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withOpacity(0.18),
                                          blurRadius: 5,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Text(
                                      sName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: isSelected ? Colors.white : const Color(0xFF0F172A),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ],
                ),

                // Floating Top Bar: Circular Back Button + "All Shops (N)" Fit-Bounds Pill
                Positioned(
                  top: MediaQuery.of(context).padding.top + 10,
                  left: 16,
                  right: 16,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                      if (_availableShops.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            setState(() => _selectedShop = null);
                            _fitMapToAllShops();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(24),
                              boxShadow: const [
                                BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 2)),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.storefront_rounded,
                                    color: Color(0xFFEF0028), size: 17),
                                const SizedBox(width: 6),
                                Text(
                                  'All Shops (${_availableShops.length})',
                                  style: const TextStyle(
                                    color: Color(0xFF0F172A),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // 2. EXPANDABLE DRAGGABLE BOTTOM SHEET
          DraggableScrollableSheet(
            initialChildSize: 0.45,
            minChildSize: 0.30,
            maxChildSize: 0.92,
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
                                  colors: [Color(0xFFEF0028), Color(0xFFC40020)],
                                ),
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFFC40020).withOpacity(0.3),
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

                    // AVAILABLE SHOPS + RECENT SEARCHES LISTVIEW
                    Expanded(
                      child: ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        children: [
                          if (_isLoadingShops)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 12),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFEF0028)),
                                  ),
                                  SizedBox(width: 10),
                                  Text(
                                    'Loading available shops on map...',
                                    style: TextStyle(fontSize: 13, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                          if (_availableShops.isNotEmpty) ...[
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8, top: 2),
                              child: Row(
                                children: [
                                  const Icon(Icons.storefront_rounded, size: 16, color: Color(0xFFEF0028)),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Available Shops (${_availableShops.length})',
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                  const Spacer(),
                                  GestureDetector(
                                    onTap: () {
                                      setState(() => _selectedShop = null);
                                      _fitMapToAllShops();
                                    },
                                    child: const Text(
                                      'Show all on map',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFFEF0028),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            ..._availableShops.map((shop) {
                              final isSelected = _selectedShop != null && _selectedShop!['id'] == shop['id'];
                              return _buildShopMapCard(
                                shop: shop,
                                isSelected: isSelected,
                                onTap: () => _focusOnShop(shop),
                                onVisitTap: () => _openShopProfile(shop),
                              );
                            }),
                            const Padding(
                              padding: EdgeInsets.only(top: 6, bottom: 8),
                              child: Text(
                                'Saved & Recent Locations',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ),
                          ],
                          ...List.generate(_recentSearches.length, (index) {
                            final item = _recentSearches[index];
                            final isSelected = _selectedShop == null && _selectedRecentIndex == index;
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
                                  _selectedShop = null;
                                  _selectedRecentIndex = index;
                                  _userLat = lat;
                                  _userLng = lng;
                                  _selectedPlaceName = primary;
                                  _addressText = primary + (secondary.isNotEmpty ? ', $secondary' : '');
                                });
                                _mapController.move(ll.LatLng(lat, lng), 14.0);
                              },
                            );
                          }),
                        ],
                      ),
                    ),

                    // Live Selected/Pinned Location Summary Bar
                    if (_selectedPlaceName.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 6, 20, 2),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              if (_isResolvingPin)
                                const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFEF0028)),
                                )
                              else
                                const Icon(Icons.location_on_rounded, color: Color(0xFFEF0028), size: 18),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _selectedPlaceName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Color(0xFF0F172A),
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    if (_addressText.trim().isNotEmpty && _addressText.trim() != _selectedPlaceName.trim())
                                      Text(
                                        _addressText,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Color(0xFF64748B),
                                          fontSize: 11,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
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
                                onPressed: _isResolvingPin
                                    ? null
                                    : () async {
                                        final chosen = _selectedPlaceName.trim().isNotEmpty &&
                                                _selectedPlaceName != 'Finding pinned address...'
                                            ? _selectedPlaceName.trim()
                                            : _addressText.trim();
                                        debugPrint("LOGCAT_DEBUG: [BaltMap] Confirmed 'Select Location': '$chosen'");
                                        if (chosen.isNotEmpty) {
                                          await _saveRecentSearch({
                                            'primary': chosen,
                                            'secondary': _addressText != chosen ? _addressText : '',
                                            'tag': 'Pinned',
                                            'lat': _userLat.toString(),
                                            'lng': _userLng.toString(),
                                          });
                                          try {
                                            final prefs = await SharedPreferences.getInstance();
                                            await prefs.setString('last_selected_publish_location', chosen);
                                          } catch (_) {}
                                        }
                                        if (context.mounted) {
                                          Navigator.pop(context, chosen);
                                        }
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

  Widget _buildShopMapCard({
    required Map<String, dynamic> shop,
    required bool isSelected,
    required VoidCallback onTap,
    required VoidCallback onVisitTap,
  }) {
    final name = shop['name'].toString();
    final logo = shop['logo'].toString();
    final category = shop['category'].toString();
    final address = shop['address'].toString();
    final bool hasLogo = logo.isNotEmpty && logo.startsWith('http');

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFFFF0F2) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? const Color(0xFFEF0028) : const Color(0xFFE2E8F0),
            width: isSelected ? 2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: isSelected
                  ? const Color(0xFFEF0028).withOpacity(0.14)
                  : Colors.black.withOpacity(0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFF1F5F9),
                border: Border.all(
                  color: isSelected ? const Color(0xFFEF0028) : const Color(0xFFE2E8F0),
                  width: 1.5,
                ),
              ),
              child: ClipOval(
                child: hasLogo
                    ? Image.network(
                        logo,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.storefront_rounded,
                          color: Color(0xFFEF0028),
                          size: 22,
                        ),
                      )
                    : const Icon(Icons.storefront_rounded, color: Color(0xFFEF0028), size: 22),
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
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Colors.black,
                          ),
                        ),
                      ),
                      if (category.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFE6EA),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            category,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFEF0028),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    address,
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
            const SizedBox(width: 8),
            GestureDetector(
              onTap: onVisitTap,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF0028),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'Visit',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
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
          color: isSelected ? const Color(0xFFFFF0F2) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? const Color(0xFFEF0028) : const Color(0xFFE2E8F0),
            width: isSelected ? 2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: isSelected
                  ? const Color(0xFFEF0028).withOpacity(0.12)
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
                color: isSelected ? const Color(0xFFEF0028) : const Color(0xFFF1F5F9),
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
                              ? const Color(0xFFEF0028).withOpacity(0.15)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          tag,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isSelected
                                ? const Color(0xFFEF0028)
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
  final List<Map<String, dynamic>> availableShops;
  const SearchLocationScreen({super.key, this.availableShops = const []});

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

    final lowerQ = query.toLowerCase();
    final List<Map<String, String>> matchedShopResults = widget.availableShops
        .where((s) {
          final n = s['name'].toString().toLowerCase();
          final c = s['category'].toString().toLowerCase();
          final a = s['address'].toString().toLowerCase();
          return n.contains(lowerQ) || c.contains(lowerQ) || a.contains(lowerQ);
        })
        .map((s) => {
              'primary': s['name'].toString(),
              'secondary': s['address'].toString(),
              'lat': s['lat'].toString(),
              'lng': s['lng'].toString(),
              'tag': 'Shop',
            })
        .toList();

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
              _searchResults = [...matchedShopResults, ...apiResults];
              _isSearching = false;
            });
            debugPrint("LOGCAT_DEBUG: [SearchLocationScreen] Returned ${matchedShopResults.length} shops + ${apiResults.length} Google results.");
            return;
          }
        }
      }
    } catch (e) {
      debugPrint('LOGCAT_DEBUG: [SearchLocationScreen] Google Places API error: $e');
    }

    if (matchedShopResults.isNotEmpty && mounted) {
      setState(() {
        _searchResults = matchedShopResults;
        _isSearching = false;
      });
      return;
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
            border: Border.all(color: const Color(0xFFEF0028), width: 1.5),
          ),
          child: Row(
            children: [
              const Icon(Icons.search, color: Color(0xFFEF0028), size: 20),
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
              color: Color(0xFFEF0028),
              backgroundColor: Color(0xFFFFF0F2),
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
            color: Color(0xFFFFF0F2),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.location_on, color: Color(0xFFEF0028), size: 22),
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
  double? _startLat;
  double? _startLng;
  String _startLabel = 'Detecting your location...';

  bool _isLoading = true;
  bool _mapReady = false;
  bool _isRoadRoute = false;
  bool _isLongDistance = false;
  String _resolvedAddress = '';
  String _distanceText = '';
  String _durationText = '';
  String _routeBadgeText = '';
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

  String _formatDistance(double km) {
    if (km < 1.0) {
      return '${(km * 1000).round()} m';
    }
    if (km < 1000.0) {
      return '${km.toStringAsFixed(1)} km';
    }
    final rounded = km.round().toString();
    final withCommas = rounded.replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
    return '$withCommas km';
  }

  String _formatDuration(double totalMinutes) {
    final mins = totalMinutes.ceil().clamp(1, 999999);
    if (mins < 60) {
      return '$mins min';
    }
    final hours = mins ~/ 60;
    final remMins = mins % 60;
    if (hours < 24) {
      return remMins > 0 ? '${hours}h ${remMins}m' : '${hours}h';
    }
    final days = hours ~/ 24;
    final remHours = hours % 24;
    return remHours > 0 ? '${days}d ${remHours}h' : '${days}d';
  }

  List<ll.LatLng> _buildGeodesicPoints(ll.LatLng start, ll.LatLng dest, {int steps = 48}) {
    final lat1 = start.latitude * math.pi / 180.0;
    final lon1 = start.longitude * math.pi / 180.0;
    final lat2 = dest.latitude * math.pi / 180.0;
    final lon2 = dest.longitude * math.pi / 180.0;

    final x1 = math.cos(lat1) * math.cos(lon1);
    final y1 = math.cos(lat1) * math.sin(lon1);
    final z1 = math.sin(lat1);

    final x2 = math.cos(lat2) * math.cos(lon2);
    final y2 = math.cos(lat2) * math.sin(lon2);
    final z2 = math.sin(lat2);

    final dot = (x1 * x2 + y1 * y2 + z1 * z2).clamp(-1.0, 1.0);
    final omega = math.acos(dot);
    if (omega < 1e-6) {
      return [start, dest];
    }

    final sinOmega = math.sin(omega);
    final points = <ll.LatLng>[];
    for (int i = 0; i <= steps; i++) {
      final t = i / steps;
      final a = math.sin((1.0 - t) * omega) / sinOmega;
      final b = math.sin(t * omega) / sinOmega;
      final x = a * x1 + b * x2;
      final y = a * y1 + b * y2;
      final z = a * z1 + b * z2;
      final lat = math.atan2(z, math.sqrt(x * x + y * y)) * 180.0 / math.pi;
      final lon = math.atan2(y, x) * 180.0 / math.pi;
      points.add(ll.LatLng(lat, lon));
    }
    return points;
  }

  void _fitFullRoute() {
    if (!mounted || !_mapReady) return;
    final points = <ll.LatLng>[
      ..._routePoints,
      ll.LatLng(_destLat, _destLng),
      if (_startLat != null && _startLng != null) ll.LatLng(_startLat!, _startLng!),
    ];
    if (points.length < 2) {
      _focusShopPin();
      return;
    }

    final media = MediaQuery.of(context);
    final topPad = media.padding.top + 88.0;
    final bottomPad = (media.padding.bottom + 280.0).clamp(160.0, media.size.height * 0.48);

    try {
      _mapController.fitCamera(
        CameraFit.coordinates(
          coordinates: points,
          padding: EdgeInsets.fromLTRB(48, topPad, 48, bottomPad),
          maxZoom: 15.5,
          minZoom: 1.8,
        ),
      );
    } catch (_) {
      final centerLat = ((_startLat ?? _destLat) + _destLat) / 2;
      final centerLng = ((_startLng ?? _destLng) + _destLng) / 2;
      _mapController.move(ll.LatLng(centerLat, centerLng), _isLongDistance ? 3.0 : 13.0);
    }
  }

  void _focusShopPin() {
    if (!mounted || !_mapReady) return;
    _mapController.move(ll.LatLng(_destLat - 0.0022, _destLng), 15.5);
  }

  void _focusUserPin() {
    if (!mounted || !_mapReady || _startLat == null || _startLng == null) return;
    _mapController.move(ll.LatLng(_startLat! - 0.0022, _startLng!), 14.5);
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

    // 2. Detect user's REAL current location (Android GPS -> ipwho.is -> ipapi.co -> ip-api.com -> Saved)
    final detected = await _detectRealUserLocation();
    if (detected != null) {
      _startLat = detected.lat;
      _startLng = detected.lng;
      _startLabel = detected.displayLabel;
      debugPrint('LOGCAT_DEBUG: [Directions] Real user location (${detected.source}): $_startLabel ($_startLat, $_startLng) -> Shop ($_destLat, $_destLng)');
    } else {
      _startLat = null;
      _startLng = null;
      _startLabel = 'Location unavailable';
      _routePoints = [];
      _distanceText = '';
      _durationText = '';
      _routeBadgeText = '';
    }

    // 3. Calculate real road route (OSRM) or accurate direct distance for intercontinental/unreachable routes
    if (_startLat != null && _startLng != null) {
      await _fetchOsrmRoute();
    }

    if (mounted) {
      setState(() {
        _isLoading = false;
        _selectedView = (_startLat != null && _startLng != null) ? 1 : 0;
      });
      if (_mapReady) {
        if (_selectedView == 1) {
          _fitFullRoute();
        } else {
          _focusShopPin();
        }
      }
    }
  }

  Future<void> _fetchOsrmRoute() async {
    if (_startLat == null || _startLng == null) return;
    final startPoint = ll.LatLng(_startLat!, _startLng!);
    final destPoint = ll.LatLng(_destLat, _destLng);

    const distanceCalc = ll.Distance();
    final directKm = distanceCalc.as(ll.LengthUnit.Kilometer, startPoint, destPoint);

    // Only attempt road driving directions when within reasonable drivable distance (<= 1,500 km)
    if (directKm <= 1500.0) {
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
            _isRoadRoute = true;
            _isLongDistance = false;
            _distanceText = _formatDistance(km);
            _durationText = '${_formatDuration(durSeconds / 60.0)} drive';
            _routeBadgeText = 'Fastest Route';
            return;
          }
        }
      } catch (e) {
        debugPrint('OSRM route error: $e');
      }
    }

    // Fallback: accurate great-circle distance & curved line (never fake a short local drive!)
    _isRoadRoute = false;
    _isLongDistance = directKm > 500.0;
    _routePoints = _buildGeodesicPoints(startPoint, destPoint, steps: directKm > 500.0 ? 48 : 16);
    _distanceText = _formatDistance(directKm);
    if (_isLongDistance) {
      _durationText = '${_formatDistance(directKm)} away';
      _routeBadgeText = 'Direct Distance';
    } else {
      _durationText = '~${_formatDuration(directKm * 2.5)} drive';
      _routeBadgeText = 'Direct Estimate';
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasStart = _startLat != null && _startLng != null;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: Stack(
        children: [
          Positioned.fill(
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: ll.LatLng(_destLat, _destLng),
                initialZoom: 13.5,
                minZoom: 1.5,
                onMapReady: () {
                  _mapReady = true;
                  if (!_isLoading) {
                    if (_selectedView == 1 && hasStart) {
                      _fitFullRoute();
                    } else {
                      _focusShopPin();
                    }
                  }
                },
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
                        strokeWidth: _isRoadRoute ? 5.5 : 4.0,
                        color: const Color(0xFFEF0028),
                        borderStrokeWidth: _isRoadRoute ? 2.0 : 1.0,
                        borderColor: Colors.white,
                        pattern: _isRoadRoute
                            ? const StrokePattern.solid()
                            : StrokePattern.dashed(segments: const [10, 7]),
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    // Real Start / User Marker
                    if (hasStart)
                      Marker(
                        point: ll.LatLng(_startLat!, _startLng!),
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
                          color: const Color(0xFFEF0028),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFEF0028).withOpacity(0.45),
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

          // Floating My Location button
          if (hasStart)
            Positioned(
              right: 16,
              bottom: MediaQuery.of(context).padding.bottom + 250,
              child: Material(
                color: Colors.white,
                shape: const CircleBorder(),
                elevation: 4,
                child: IconButton(
                  tooltip: 'Focus My Location',
                  icon: const Icon(Icons.my_location, color: Color(0xFF2563EB), size: 22),
                  onPressed: _focusUserPin,
                ),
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
                        const Icon(Icons.directions, color: Color(0xFFEF0028), size: 20),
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
                              color: Color(0xFFEF0028),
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
                          color: Color(0xFFFFF0F2),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.storefront_rounded, color: Color(0xFFEF0028), size: 24),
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
                  if (hasStart) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: const BoxDecoration(
                            color: Color(0xFF2563EB),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'From: $_startLabel',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF475569),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (_distanceText.isNotEmpty || _durationText.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _isLongDistance ? Icons.public_rounded : Icons.directions_car_rounded,
                            color: const Color(0xFFEF0028),
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _isLongDistance ? _durationText : '$_durationText ($_distanceText)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFEF0028),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _routeBadgeText,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _isRoadRoute
                                  ? const Color(0xFF10B981)
                                  : const Color(0xFF64748B),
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
                            _focusShopPin();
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
                            _fitFullRoute();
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
          backgroundColor: const Color(0xFFEF0028),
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
