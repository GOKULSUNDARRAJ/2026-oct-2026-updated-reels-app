import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import '../api_config.dart';
import 'profile_image_crop_screen.dart';

class CustomerEditProfileScreen extends StatefulWidget {
  final String currentName;
  final String currentBio;
  final String currentPhone;
  final String currentEmail;
  final String currentPhotoUrl;
  final Future<bool> Function(
    String name,
    String bio,
    String phone,
    String email,
    String userPhoto,
  ) onSave;

  const CustomerEditProfileScreen({
    Key? key,
    required this.currentName,
    required this.currentBio,
    required this.currentPhone,
    required this.currentEmail,
    required this.currentPhotoUrl,
    required this.onSave,
  }) : super(key: key);

  @override
  State<CustomerEditProfileScreen> createState() => _CustomerEditProfileScreenState();
}

class _CustomerEditProfileScreenState extends State<CustomerEditProfileScreen> {
  late TextEditingController _nameController;
  late TextEditingController _bioController;
  late TextEditingController _phoneController;
  late TextEditingController _emailController;

  late String _avatarUrl;
  File? _localAvatarFile;
  bool _isUploadingAvatar = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.currentName);
    _bioController = TextEditingController(text: widget.currentBio);
    _phoneController = TextEditingController(text: widget.currentPhone);
    _emailController = TextEditingController(text: widget.currentEmail);

    _avatarUrl = widget.currentPhotoUrl;
    if (_avatarUrl.contains('photo-1568901346375')) {
      _avatarUrl = '';
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadAvatar(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(source: source, imageQuality: 85);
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

      // 1. Direct Server Upload
      try {
        final uploadUri = Uri.parse('${ApiConfig.baseUrl}/user/upload-media');
        final res = await http.post(
          uploadUri,
          headers: {
            'x-file-name': fileName,
            'Content-Type': 'application/octet-stream',
          },
          body: fileBytes,
        ).timeout(const Duration(seconds: 25));

        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          if (data['url'] != null && data['url'].toString().isNotEmpty) {
            uploadedUrl = data['url'].toString();
          }
        }
      } catch (srvErr) {
        debugPrint("Avatar server upload error: $srvErr");
      }

      // 2. Fallback to Firebase Storage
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
          debugPrint("Avatar firebase upload error: $fbErr");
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
        await prefs.setString('profilePhoto', uploadedUrl);
      }
    } catch (e) {
      debugPrint("Error picking avatar: $e");
    } finally {
      if (mounted) {
        setState(() {
          _isUploadingAvatar = false;
        });
      }
    }
  }

  void _showAvatarOptionsBottomSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Change Profile Photo',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined, color: Color(0xFF0F172A)),
                title: const Text(
                  'Choose from Gallery',
                  style: TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w500),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndUploadAvatar(ImageSource.gallery);
                },
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined, color: Color(0xFF0F172A)),
                title: const Text(
                  'Take Photo',
                  style: TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w500),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndUploadAvatar(ImageSource.camera);
                },
              ),
              if (_avatarUrl.isNotEmpty || _localAvatarFile != null)
                ListTile(
                  leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
                  title: const Text('Remove Current Picture', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w500)),
                  onTap: () async {
                    Navigator.pop(ctx);
                    setState(() {
                      _avatarUrl = '';
                      _localAvatarFile = null;
                    });
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setString('userPhoto', '');
                    await prefs.setString('profilePhoto', '');
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleSave() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Name cannot be empty')),
      );
      return;
    }

    setState(() {
      _isSaving = true;
    });

    final bio = _bioController.text.trim();
    final phone = _phoneController.text.trim();
    final email = _emailController.text.trim();
    final photo = _avatarUrl;

    try {
      final success = await widget.onSave(name, bio, phone, email, photo);
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Profile updated successfully!'),
              backgroundColor: Color(0xFF1E232C),
            ),
          );
          Navigator.pop(context, true);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to update profile')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Color(0xFF0F172A), size: 26),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Edit profile',
          style: TextStyle(
            color: Color(0xFF0F172A),
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
        actions: [
          _isSaving
              ? const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16.0, vertical: 14.0),
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Color(0xFFEF0028),
                    ),
                  ),
                )
              : IconButton(
                  icon: const Icon(Icons.check, color: Color(0xFFEF0028), size: 28),
                  onPressed: _handleSave,
                ),
        ],
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Circular Avatar Preview
            Center(
              child: GestureDetector(
                onTap: _showAvatarOptionsBottomSheet,
                child: Stack(
                  children: [
                    Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFFF1F5F9),
                        border: Border.all(color: const Color(0xFFE2E8F0), width: 2),
                        image: _localAvatarFile != null
                            ? DecorationImage(
                                image: FileImage(_localAvatarFile!),
                                fit: BoxFit.cover,
                              )
                            : (_avatarUrl.isNotEmpty && _avatarUrl.startsWith('http'))
                                ? DecorationImage(
                                    image: CachedNetworkImageProvider(_avatarUrl),
                                    fit: BoxFit.cover,
                                  )
                                : const DecorationImage(
                                    image: AssetImage('assets/icons/avatar_placeholder.png'),
                                    fit: BoxFit.cover,
                                  ),
                      ),
                    ),
                    if (_isUploadingAvatar)
                      Container(
                        width: 100,
                        height: 100,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black38,
                        ),
                        child: const Center(
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.5,
                          ),
                        ),
                      ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: const BoxDecoration(
                          color: Color(0xFFEF0028),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.camera_alt,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: _showAvatarOptionsBottomSheet,
              child: const Text(
                'Change profile photo',
                style: TextStyle(
                  color: Color(0xFFEF0028),
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Form Fields
            _buildTextField(
              label: 'Name',
              controller: _nameController,
              hint: 'Enter your full name',
              prefixIcon: Icons.person_outline,
            ),
            const SizedBox(height: 18),

            _buildTextField(
              label: 'Bio',
              controller: _bioController,
              hint: 'Tell others about yourself',
              prefixIcon: Icons.info_outline,
              maxLines: 3,
            ),
            const SizedBox(height: 18),

            _buildTextField(
              label: 'Phone number',
              controller: _phoneController,
              hint: 'Enter your phone number',
              prefixIcon: Icons.phone_outlined,
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 18),

            _buildTextField(
              label: 'Email address',
              controller: _emailController,
              hint: 'Enter your email address',
              prefixIcon: Icons.email_outlined,
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 32),

            // Save Button
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: _isSaving ? null : _handleSave,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1E232C),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: _isSaving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Save Changes',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField({
    required String label,
    required TextEditingController controller,
    required String hint,
    required IconData prefixIcon,
    int maxLines = 1,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFF475569),
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: maxLines > 1
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 14, top: 13),
                      child: Icon(
                        prefixIcon,
                        color: const Color(0xFF64748B),
                        size: 20,
                      ),
                    ),
                    Expanded(
                      child: TextField(
                        controller: controller,
                        maxLines: maxLines,
                        keyboardType: keyboardType,
                        style: const TextStyle(
                          color: Color(0xFF0F172A),
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                          border: InputBorder.none,
                          hintText: hint,
                          hintStyle: const TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : TextField(
                  controller: controller,
                  maxLines: maxLines,
                  keyboardType: keyboardType,
                  style: const TextStyle(
                    color: Color(0xFF0F172A),
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: InputBorder.none,
                    hintText: hint,
                    hintStyle: const TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 14,
                    ),
                    prefixIcon: Icon(
                      prefixIcon,
                      color: const Color(0xFF64748B),
                      size: 20,
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}
