import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import '../api_config.dart';
import 'profile_image_crop_screen.dart';
class EditProfileScreen extends StatefulWidget {
  final String currentName;
  final String currentBio;
  final String currentPhone;
  final String currentCategory;
  final String currentWebsite;
  final String currentEmail;
  final String currentPhotoUrl;
  final String currentCoverUrl;
  final String currentLocation;
  final String currentAddress;
  final String currentOpeningHours;
  final Future<bool> Function(
    String name,
    String bio,
    String phone,
    String category,
    String website,
    String email,
    String userPhoto,
    String coverUrl,
    String location,
    String address,
    String openingHours,
  ) onSave;

  const EditProfileScreen({
    Key? key,
    required this.currentName,
    required this.currentBio,
    required this.currentPhone,
    required this.currentCategory,
    required this.currentWebsite,
    required this.currentEmail,
    required this.currentPhotoUrl,
    this.currentCoverUrl = '',
    this.currentLocation = '',
    this.currentAddress = '',
    this.currentOpeningHours = '',
    required this.onSave,
  }) : super(key: key);

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late TextEditingController _nameController;
  late TextEditingController _bioController;
  late TextEditingController _categoryController;
  late TextEditingController _phoneController;
  late TextEditingController _websiteController;
  late TextEditingController _emailController;
  late TextEditingController _locationController;
  late TextEditingController _addressController;
  late List<Map<String, dynamic>> _weeklySchedule;
  late String _avatarUrl;
  late String _coverUrl;
  File? _localCoverFile;
  File? _localAvatarFile;
  bool _isUploadingAvatar = false;
  bool _isUploadingCover = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.currentName);
    _bioController = TextEditingController(text: widget.currentBio);
    _categoryController = TextEditingController(text: widget.currentCategory);
    _phoneController = TextEditingController(text: widget.currentPhone);
    _websiteController = TextEditingController(text: widget.currentWebsite);
    _emailController = TextEditingController(text: widget.currentEmail);
    _locationController = TextEditingController(text: widget.currentLocation);
    _addressController = TextEditingController(text: widget.currentAddress);
    _initWeeklySchedule(widget.currentOpeningHours);

    _avatarUrl = widget.currentPhotoUrl;
    String initialCover = widget.currentCoverUrl;
    if (initialCover.isNotEmpty && !initialCover.startsWith('http') && !File(initialCover).existsSync()) {
      initialCover = 'https://firebasestorage.googleapis.com/v0/b/${ApiConfig.storageBucket}/o/profile_covers%2F$initialCover';
    }
    _coverUrl = initialCover;
    _loadSavedMediaFromStorage();
  }

  void _initWeeklySchedule(String raw) {
    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    if (raw.trim().isEmpty) {
      _weeklySchedule = days.map((d) => {
        'day': d,
        'isOpen': true,
        'openTime': '10:00 AM',
        'closeTime': '11:00 PM',
      }).toList();
      return;
    }

    // Check if raw is formatted as JSON
    if (raw.trim().startsWith('{') && raw.trim().endsWith('}')) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          _weeklySchedule = days.map((d) {
            final val = (decoded[d] ?? decoded[d.toLowerCase()] ?? decoded[d.substring(0, 3)])?.toString() ?? '';
            final isClosed = val.toLowerCase().contains('closed') || val.isEmpty;
            String openT = '10:00 AM';
            String closeT = '11:00 PM';
            if (!isClosed && (val.contains('-') || val.contains('–') || val.contains('—'))) {
              final parts = val.split(RegExp(r'[\-–—]'));
              if (parts.length >= 2) {
                openT = parts[0].trim();
                closeT = parts[1].trim();
              }
            }
            return {
              'day': d,
              'isOpen': !isClosed,
              'openTime': openT,
              'closeTime': closeT,
            };
          }).toList();
          return;
        }
      } catch (_) {}
    }

    final lines = raw.split(RegExp(r'[\r\n]+')).map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    final map = <String, Map<String, dynamic>>{};

    for (final line in lines) {
      for (final day in days) {
        final prefix = RegExp('^${day}[:\\-\\s]+', caseSensitive: false);
        if (prefix.hasMatch(line)) {
          final hours = line.replaceFirst(prefix, '').trim();
          final isClosed = hours.toLowerCase().contains('closed');
          String openT = '10:00 AM';
          String closeT = '11:00 PM';
          if (!isClosed && (hours.contains('-') || hours.contains('–') || hours.contains('—'))) {
            final parts = hours.split(RegExp(r'[\-–—]'));
            if (parts.length >= 2) {
              openT = parts[0].trim();
              closeT = parts[1].trim();
            }
          }
          map[day] = {
            'day': day,
            'isOpen': !isClosed,
            'openTime': openT,
            'closeTime': closeT,
          };
          break;
        }
      }
    }

    _weeklySchedule = days.map((d) {
      if (map.containsKey(d)) return map[d]!;
      return {
        'day': d,
        'isOpen': true,
        'openTime': '10:00 AM',
        'closeTime': '11:00 PM',
      };
    }).toList();
  }

  String _serializeWeeklySchedule() {
    return _weeklySchedule.map((entry) {
      final day = entry['day'];
      final isOpen = entry['isOpen'] == true;
      if (!isOpen) {
        return '$day: Closed';
      }
      return '$day: ${entry['openTime']} - ${entry['closeTime']}';
    }).join('\n');
  }

  String _formatTimeOfDay(TimeOfDay tod) {
    final hour = tod.hourOfPeriod == 0 ? 12 : tod.hourOfPeriod;
    final minute = tod.minute.toString().padLeft(2, '0');
    final period = tod.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:$minute $period';
  }

  TimeOfDay _parseTimeOfDay(String str) {
    try {
      final clean = str.trim().toUpperCase();
      final isPM = clean.contains('PM');
      final digits = clean.replaceAll(RegExp(r'[^0-9:]'), '');
      final parts = digits.split(':');
      int h = int.parse(parts[0]);
      int m = parts.length > 1 ? int.parse(parts[1]) : 0;
      if (isPM && h < 12) h += 12;
      if (!isPM && h == 12) h = 0;
      return TimeOfDay(hour: h.clamp(0, 23), minute: m.clamp(0, 59));
    } catch (_) {
      return const TimeOfDay(hour: 10, minute: 0);
    }
  }

  Future<void> _loadSavedMediaFromStorage() async {
    final prefs = await SharedPreferences.getInstance();
    if (_locationController.text.isEmpty) {
      final savedLoc = prefs.getString('userLocation') ?? prefs.getString('shopLocation') ?? prefs.getString('location') ?? '';
      if (savedLoc.isNotEmpty && mounted) {
        setState(() {
          _locationController.text = savedLoc;
        });
      }
    }
    if (_addressController.text.isEmpty) {
      final savedAddr = prefs.getString('userAddress') ?? prefs.getString('shopAddress') ?? prefs.getString('address') ?? '';
      if (savedAddr.isNotEmpty && mounted) {
        setState(() {
          _addressController.text = savedAddr;
        });
      }
    }
    if (widget.currentOpeningHours.isEmpty) {
      final savedHours = prefs.getString('userOpeningHours') ?? prefs.getString('shopOpeningHours') ?? prefs.getString('openingHours') ?? '';
      if (savedHours.isNotEmpty && mounted) {
        setState(() {
          _initWeeklySchedule(savedHours);
        });
      }
    }
    if (_coverUrl.isEmpty) {
      String savedCover = prefs.getString('shopCoverImage') ??
          prefs.getString('profile_cover_${widget.currentName}') ??
          prefs.getString('profile_cover_${_nameController.text.trim()}') ??
          '';
      if (savedCover.isNotEmpty) {
        if (!savedCover.startsWith('http') && !File(savedCover).existsSync()) {
          savedCover = 'https://firebasestorage.googleapis.com/v0/b/${ApiConfig.storageBucket}/o/profile_covers%2F$savedCover';
        }
        if (mounted) {
          setState(() {
            _coverUrl = savedCover;
          });
        }
      }
    }
    if (_avatarUrl.isEmpty) {
      final savedPhoto = prefs.getString('userPhoto') ??
          prefs.getString('profile_photo_${widget.currentName}') ??
          prefs.getString('profile_photo_${_nameController.text.trim()}') ??
          '';
      if (savedPhoto.isNotEmpty && mounted) {
        setState(() {
          _avatarUrl = savedPhoto;
        });
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    _categoryController.dispose();
    _phoneController.dispose();
    _websiteController.dispose();
    _emailController.dispose();
    _locationController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadCover() async {
    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
      if (pickedFile == null) return;

      final file = File(pickedFile.path);
      setState(() {
        _localCoverFile = file;
        _isUploadingCover = true;
      });

      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = "cover_${timestamp}.jpg";
      final fileBytes = await file.readAsBytes();

      String? uploadedUrl;

      // 1. Direct Server Upload to reels.cabera.com
      try {
        final uploadUri = Uri.parse('${ApiConfig.baseUrl}/user/upload-media');
        debugPrint("UPLOAD_MEDIA: Uploading cover to $uploadUri (${fileBytes.length} bytes)...");
        final res = await http.post(
          uploadUri,
          headers: {
            'x-file-name': fileName,
            'Content-Type': 'application/octet-stream',
          },
          body: fileBytes,
        ).timeout(const Duration(seconds: 25));
        debugPrint("UPLOAD_MEDIA: Cover upload status: ${res.statusCode}, body: ${res.body}");
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          if (data['url'] != null && data['url'].toString().isNotEmpty) {
            uploadedUrl = data['url'].toString();
          }
        }
      } catch (srvErr) {
        debugPrint("UPLOAD_MEDIA: Server upload failed: $srvErr");
      }

      // 2. Fallback to Firebase Storage if server didn't return URL
      if (uploadedUrl == null || uploadedUrl.isEmpty) {
        try {
          FirebaseStorage storage;
          try {
            storage = FirebaseStorage.instanceFor(bucket: ApiConfig.storageBucket);
          } catch (_) {
            storage = FirebaseStorage.instance;
          }
          final storageRef = storage.ref().child('profile_covers/$fileName');
          final uploadTask = await storageRef.putFile(
            file,
            SettableMetadata(contentType: 'image/jpeg'),
          );
          uploadedUrl = await uploadTask.ref.getDownloadURL();
        } catch (fbErr) {
          debugPrint("UPLOAD_MEDIA: Firebase cover fallback error: $fbErr");
        }
      }

      if (uploadedUrl != null && uploadedUrl.isNotEmpty) {
        if (mounted) {
          setState(() {
            _coverUrl = uploadedUrl!;
          });
        }
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('shopCoverImage', uploadedUrl);
        await prefs.setString('profile_cover_${widget.currentName}', uploadedUrl);
        await prefs.setString('profile_cover_${_nameController.text.trim()}', uploadedUrl);
        debugPrint("UPLOAD_MEDIA: Cover upload successful: $_coverUrl");
      }
    } catch (e) {
      debugPrint("Error picking/uploading cover: $e");
    } finally {
      if (mounted) {
        setState(() {
          _isUploadingCover = false;
        });
      }
    }
  }

  Future<void> _pickAndUploadAvatar() async {
    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
      if (pickedFile == null) return;

      if (!mounted) return;
      final File? croppedFile = await Navigator.push<File>(
        context,
        MaterialPageRoute(
          builder: (context) => ProfileImageCropScreen(imageFile: File(pickedFile.path)),
        ),
      );

      if (croppedFile == null) return;

      setState(() {
        _localAvatarFile = croppedFile;
        _isUploadingAvatar = true;
      });

      final file = croppedFile;
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = "avatar_${timestamp}.jpg";
      final fileBytes = await file.readAsBytes();

      String? uploadedUrl;

      // 1. Direct Server Upload to reels.cabera.com
      try {
        final uploadUri = Uri.parse('${ApiConfig.baseUrl}/user/upload-media');
        debugPrint("UPLOAD_MEDIA: Uploading avatar to $uploadUri (${fileBytes.length} bytes)...");
        final res = await http.post(
          uploadUri,
          headers: {
            'x-file-name': fileName,
            'Content-Type': 'application/octet-stream',
          },
          body: fileBytes,
        ).timeout(const Duration(seconds: 25));
        debugPrint("UPLOAD_MEDIA: Avatar upload status: ${res.statusCode}, body: ${res.body}");
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          if (data['url'] != null && data['url'].toString().isNotEmpty) {
            uploadedUrl = data['url'].toString();
          }
        }
      } catch (srvErr) {
        debugPrint("UPLOAD_MEDIA: Server avatar upload failed: $srvErr");
      }

      // 2. Fallback to Firebase Storage if server didn't return URL
      if (uploadedUrl == null || uploadedUrl.isEmpty) {
        try {
          FirebaseStorage storage;
          try {
            storage = FirebaseStorage.instanceFor(bucket: ApiConfig.storageBucket);
          } catch (_) {
            storage = FirebaseStorage.instance;
          }
          final storageRef = storage.ref().child('profile_photos/$fileName');
          final uploadTask = await storageRef.putFile(
            file,
            SettableMetadata(contentType: 'image/jpeg'),
          );
          uploadedUrl = await uploadTask.ref.getDownloadURL();
        } catch (fbErr) {
          debugPrint("UPLOAD_MEDIA: Firebase avatar fallback error: $fbErr");
        }
      }

      if (uploadedUrl != null && uploadedUrl.isNotEmpty) {
        if (mounted) {
          setState(() {
            _avatarUrl = uploadedUrl!;
          });
        }
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('userPhoto', uploadedUrl);
        await prefs.setString('profile_photo_${widget.currentName}', uploadedUrl);
        await prefs.setString('profile_photo_${_nameController.text.trim()}', uploadedUrl);
        debugPrint("UPLOAD_MEDIA: Avatar upload successful: $_avatarUrl");
      }
    } catch (e) {
      debugPrint("Error picking/uploading avatar: $e");
    } finally {
      if (mounted) {
        setState(() {
          _isUploadingAvatar = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        shape: const Border(
          bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1),
        ),
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: Color(0xFF0F172A), size: 26),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Edit profile',
          style: TextStyle(
            color: Color(0xFF0F172A),
            fontSize: 18,
            fontWeight: FontWeight.bold,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          if (_isSaving)
            const Center(
              child: Padding(
                padding: EdgeInsets.only(right: 16.0),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(color: Color(0xFFE9610B), strokeWidth: 2),
                ),
              ),
            )
          else
            IconButton(
              icon: const Icon(Icons.check, color: Color(0xFFE9610B), size: 28),
              onPressed: () async {
                final cleanName = _nameController.text.trim();
                final cleanBio = _bioController.text.trim();
                final cleanPhone = _phoneController.text.trim();
                final cleanCategory = _categoryController.text.trim();
                final cleanWebsite = _websiteController.text.trim();
                final cleanEmail = _emailController.text.trim();
                final cleanLocation = _locationController.text.trim();
                final cleanAddress = _addressController.text.trim();
                final serializedHours = _serializeWeeklySchedule();

                debugPrint("LOGCAT_DEBUG: [EditProfileScreen] Save checkmark pressed. Name='$cleanName', Bio='$cleanBio', Phone='$cleanPhone', Category='$cleanCategory', Location='$cleanLocation', Address='$cleanAddress'");
                setState(() => _isSaving = true);
                final prefs = await SharedPreferences.getInstance();
                if (_coverUrl.isNotEmpty) {
                  await prefs.setString('shopCoverImage', _coverUrl);
                  await prefs.setString('profile_cover_$cleanName', _coverUrl);
                  await prefs.setString('profile_cover_${widget.currentName}', _coverUrl);
                }
                if (_avatarUrl.isNotEmpty) {
                  await prefs.setString('userPhoto', _avatarUrl);
                  await prefs.setString('profile_photo_$cleanName', _avatarUrl);
                  await prefs.setString('profile_photo_${widget.currentName}', _avatarUrl);
                }
                await prefs.setString('userLocation', cleanLocation);
                await prefs.setString('shopLocation', cleanLocation);
                await prefs.setString('location', cleanLocation);

                await prefs.setString('userAddress', cleanAddress);
                await prefs.setString('shopAddress', cleanAddress);
                await prefs.setString('address', cleanAddress);

                await prefs.setString('userOpeningHours', serializedHours);
                await prefs.setString('shopOpeningHours', serializedHours);
                await prefs.setString('openingHours', serializedHours);

                final success = await widget.onSave(
                  cleanName,
                  cleanBio,
                  cleanPhone,
                  cleanCategory,
                  cleanWebsite,
                  cleanEmail,
                  _avatarUrl,
                  _coverUrl,
                  cleanLocation,
                  cleanAddress,
                  serializedHours,
                );
                debugPrint("LOGCAT_DEBUG: [EditProfileScreen] widget.onSave completed with success=$success");
                if (mounted) {
                  setState(() => _isSaving = false);
                  if (success) {
                    Navigator.pop(context, _coverUrl);
                  }
                }
              },
            ),
        ],
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Cover Image Banner + Overlapping Profile Avatar Section
            Stack(
              alignment: Alignment.topCenter,
              clipBehavior: Clip.none,
              children: [
                // Cover Image Banner
                GestureDetector(
                  onTap: _pickAndUploadCover,
                  child: Container(
                    height: 140,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: const Color(0xFFE2E8F0),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.04),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                      image: DecorationImage(
                        image: () {
                          if (_localCoverFile != null && _localCoverFile!.existsSync()) {
                            return FileImage(_localCoverFile!) as ImageProvider;
                          }
                          if (_coverUrl.isNotEmpty) {
                            if (_coverUrl.startsWith('http') && !_coverUrl.contains('photo-1504674900247') && !_coverUrl.contains('photo-1517248135467')) {
                              return NetworkImage(_coverUrl) as ImageProvider;
                            }
                            if (File(_coverUrl).existsSync()) {
                              return FileImage(File(_coverUrl)) as ImageProvider;
                            }
                          }
                          return const AssetImage('assets/icons/cover_placeholder.png');
                        }(),
                        fit: BoxFit.cover,
                      ),
                    ),
                    child: Stack(
                      children: [
                        if (_isUploadingCover)
                          Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              color: Colors.black54,
                            ),
                            child: const Center(
                              child: CircularProgressIndicator(color: Color(0xFFE9610B)),
                            ),
                          ),
                        // Top-right Cover change badge
                        Positioned(
                          top: 10,
                          right: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.65),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.white24),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                Icon(Icons.camera_alt_rounded, color: Colors.white, size: 13),
                                SizedBox(width: 4),
                                Text(
                                  'Cover',
                                  style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Overlapping Avatar and Edit Button
                Padding(
                  padding: const EdgeInsets.only(top: 85),
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: _pickAndUploadAvatar,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: 88,
                              height: 88,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0xFFF1F5F9),
                                border: Border.all(color: Colors.white, width: 3.5),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.12),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                                image: DecorationImage(
                                  image: () {
                                    if (_localAvatarFile != null && _localAvatarFile!.existsSync()) {
                                      return FileImage(_localAvatarFile!) as ImageProvider;
                                    }
                                    if (_avatarUrl.isNotEmpty) {
                                      if (_avatarUrl.startsWith('http') && !_avatarUrl.contains('photo-1568901346375')) {
                                        return NetworkImage(_avatarUrl) as ImageProvider;
                                      }
                                      if (File(_avatarUrl).existsSync()) {
                                        return FileImage(File(_avatarUrl)) as ImageProvider;
                                      }
                                    }
                                    return const AssetImage('assets/icons/avatar_placeholder.png');
                                  }(),
                                  fit: BoxFit.cover,
                                ),
                              ),
                              child: _isUploadingAvatar
                                  ? Container(
                                      decoration: const BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.black54,
                                      ),
                                      child: const Center(
                                        child: CircularProgressIndicator(color: Color(0xFFE9610B)),
                                      ),
                                    )
                                  : null,
                            ),
                            Positioned(
                              bottom: 0,
                              right: 0,
                              child: Container(
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE9610B),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 2),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.15),
                                      blurRadius: 4,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 13),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: _pickAndUploadAvatar,
                        child: const Text(
                          'Edit picture or avatar',
                          style: TextStyle(
                            color: Color(0xFF0284C7),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Section 1: Basic Information
            _buildSectionHeader('Basic Information', Icons.storefront_outlined),
            const SizedBox(height: 8),

            // Name Field
            _buildInstagramTextField('Shop / Business Name', _nameController),

            // Bio Field
            _buildInstagramTextField('Bio / Description', _bioController, maxLines: 3),

            // Category Field
            _buildInstagramTextField('Category', _categoryController),

            // Phone Field
            _buildInstagramTextField('Phone Number', _phoneController),

            // Website Field
            _buildInstagramTextField('Website', _websiteController),

            // Email Field
            _buildInstagramTextField('Email Address', _emailController),

            const SizedBox(height: 20),

            // Section 2: Location & Address
            _buildSectionHeader('Location & Address', Icons.location_on_outlined),
            const SizedBox(height: 8),

            // City / Location Name Field
            _buildInstagramTextField('City / Location Name (e.g. Downtown / New York)', _locationController),

            // Full Street Address Field
            _buildInstagramTextField('Full Street Address (e.g. 123 Main Street, Suite 400)', _addressController, maxLines: 2),

            const SizedBox(height: 20),

            // Section 3: Opening Hours Schedule
            _buildWeeklyScheduleEditor(),

            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF3EB),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: const Color(0xFFE9610B), size: 16),
          ),
          const SizedBox(width: 10),
          Text(
            title,
            style: const TextStyle(
              color: Color(0xFF0F172A),
              fontSize: 16,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWeeklyScheduleEditor() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF3EB),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.access_time_rounded, color: Color(0xFFE9610B), size: 16),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'Opening Hours',
                    style: TextStyle(
                      color: Color(0xFF0F172A),
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.2,
                    ),
                  ),
                ],
              ),
              // Preset button
              GestureDetector(
                onTap: () {
                  setState(() {
                    for (var d in _weeklySchedule) {
                      d['isOpen'] = true;
                      d['openTime'] = '10:00 AM';
                      d['closeTime'] = '11:00 PM';
                    }
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('All days set to 10:00 AM – 11:00 PM'),
                      duration: Duration(seconds: 1),
                    ),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3EB),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFFFD8BF)),
                  ),
                  child: const Text(
                    'All 10 AM - 11 PM',
                    style: TextStyle(
                      color: Color(0xFFE9610B),
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Set opening and closing times for each day of the week.',
            style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
          ),
          const Divider(color: Color(0xFFF1F5F9), height: 24, thickness: 1),
          ..._weeklySchedule.asMap().entries.map((entry) {
            final Map<String, dynamic> dayData = entry.value;
            final String dayName = dayData['day'] as String;
            final bool isOpen = dayData['isOpen'] == true;
            final String openTime = dayData['openTime'] as String? ?? '10:00 AM';
            final String closeTime = dayData['closeTime'] as String? ?? '11:00 PM';

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isOpen ? const Color(0xFFF8FAFC) : const Color(0xFFF8FAFC).withOpacity(0.6),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isOpen ? const Color(0xFFE2E8F0) : const Color(0xFFF1F5F9),
                ),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Text(
                            dayName,
                            style: TextStyle(
                              color: isOpen ? const Color(0xFF0F172A) : const Color(0xFF94A3B8),
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(width: 8),
                          // Open / Closed toggle chip
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                dayData['isOpen'] = !isOpen;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color: isOpen
                                    ? const Color(0xFFECFDF5)
                                    : const Color(0xFFFEF2F2),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isOpen
                                      ? const Color(0xFFA7F3D0)
                                      : const Color(0xFFFECACA),
                                ),
                              ),
                              child: Text(
                                isOpen ? 'Open' : 'Closed',
                                style: TextStyle(
                                  color: isOpen ? const Color(0xFF059669) : const Color(0xFFDC2626),
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      // Copy to all button
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            for (var d in _weeklySchedule) {
                              d['isOpen'] = isOpen;
                              d['openTime'] = openTime;
                              d['closeTime'] = closeTime;
                            }
                          });
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Copied $dayName hours to all days'),
                              duration: const Duration(seconds: 1),
                            ),
                          );
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.copy_rounded, size: 12, color: Color(0xFFE9610B)),
                            SizedBox(width: 4),
                            Text(
                              'Copy to all',
                              style: TextStyle(
                                color: Color(0xFFE9610B),
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (isOpen) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        // Open Time Box
                        Expanded(
                          child: GestureDetector(
                            onTap: () async {
                              final currentTod = _parseTimeOfDay(openTime);
                              final picked = await showTimePicker(
                                context: context,
                                initialTime: currentTod,
                                builder: (context, child) {
                                  return Theme(
                                    data: Theme.of(context).copyWith(
                                      colorScheme: const ColorScheme.light(
                                        primary: Color(0xFFE9610B),
                                        onPrimary: Colors.white,
                                        surface: Colors.white,
                                        onSurface: Color(0xFF0F172A),
                                      ),
                                      textButtonTheme: TextButtonThemeData(
                                        style: TextButton.styleFrom(foregroundColor: const Color(0xFFE9610B)),
                                      ),
                                    ),
                                    child: child!,
                                  );
                                },
                              );
                              if (picked != null) {
                                setState(() {
                                  dayData['openTime'] = _formatTimeOfDay(picked);
                                });
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFCBD5E1)),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.02),
                                    blurRadius: 2,
                                    offset: const Offset(0, 1),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    openTime,
                                    style: const TextStyle(
                                      color: Color(0xFF0F172A),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const Icon(Icons.access_time_rounded, size: 14, color: Color(0xFF64748B)),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8.0),
                          child: Text(
                            'to',
                            style: TextStyle(color: Color(0xFF64748B), fontSize: 12, fontWeight: FontWeight.w500),
                          ),
                        ),
                        // Close Time Box
                        Expanded(
                          child: GestureDetector(
                            onTap: () async {
                              final currentTod = _parseTimeOfDay(closeTime);
                              final picked = await showTimePicker(
                                context: context,
                                initialTime: currentTod,
                                builder: (context, child) {
                                  return Theme(
                                    data: Theme.of(context).copyWith(
                                      colorScheme: const ColorScheme.light(
                                        primary: Color(0xFFE9610B),
                                        onPrimary: Colors.white,
                                        surface: Colors.white,
                                        onSurface: Color(0xFF0F172A),
                                      ),
                                      textButtonTheme: TextButtonThemeData(
                                        style: TextButton.styleFrom(foregroundColor: const Color(0xFFE9610B)),
                                      ),
                                    ),
                                    child: child!,
                                  );
                                },
                              );
                              if (picked != null) {
                                setState(() {
                                  dayData['closeTime'] = _formatTimeOfDay(picked);
                                });
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFCBD5E1)),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.02),
                                    blurRadius: 2,
                                    offset: const Offset(0, 1),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    closeTime,
                                    style: const TextStyle(
                                      color: Color(0xFF0F172A),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const Icon(Icons.access_time_rounded, size: 14, color: Color(0xFF64748B)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          }).toList(),
        ],
      ),
    );
  }

  Widget _buildInstagramTextField(String label, TextEditingController controller, {int maxLines = 1}) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFF64748B),
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 3),
          TextField(
            controller: controller,
            style: const TextStyle(
              color: Color(0xFF0F172A),
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
            maxLines: maxLines,
            cursorColor: const Color(0xFFE9610B),
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
            ),
          ),
        ],
      ),
    );
  }
}
