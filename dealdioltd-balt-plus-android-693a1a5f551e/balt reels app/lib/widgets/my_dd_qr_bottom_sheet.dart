import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../mydd_auth_service.dart';

/// Opens the clean "Your QR Code" card strictly in a bottom sheet
/// Reference: User requested "just show this only in bottom sheet"
void showMyDdQrBottomSheet(BuildContext context, {String? initialQrData}) {
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.white,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => MyDdQrBottomSheet(qrData: initialQrData),
  );
}

class MyDdQrBottomSheet extends StatefulWidget {
  final String? qrData;

  const MyDdQrBottomSheet({Key? key, this.qrData}) : super(key: key);

  @override
  State<MyDdQrBottomSheet> createState() => _MyDdQrBottomSheetState();
}

class _MyDdQrBottomSheetState extends State<MyDdQrBottomSheet> {
  static const Color _purpleColor = Color(0xFF411B66);

  String _qrData = '';
  String _cardNo = '';
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadQrData();
  }

  Future<void> _loadQrData() async {
    final prefs = await SharedPreferences.getInstance();

    final storedUuid = prefs.getString('mydd_user_uuid');
    final storedQrCode = prefs.getString('mydd_qrcode');
    final storedMobile = prefs.getString('userMobile') ?? prefs.getString('userPhone') ?? '';
    final storedUserId = prefs.getString('mydd_user_id') ?? prefs.getString('user_id') ?? '';
    final accessToken = prefs.getString('mydd_access_token') ?? prefs.getString('auth_token');

    String effectiveQr = widget.qrData ?? '';
    if (effectiveQr.isEmpty) {
      if (storedUuid != null && storedUuid.isNotEmpty) {
        effectiveQr = storedUuid;
      } else if (storedQrCode != null && storedQrCode.isNotEmpty) {
        effectiveQr = storedQrCode;
      } else if (storedMobile.isNotEmpty) {
        effectiveQr = storedMobile;
      } else if (storedUserId.isNotEmpty) {
        effectiveQr = 'MYDD-$storedUserId';
      } else {
        effectiveQr = 'MYDD_USER';
      }
    }

    String effectiveCardNo = storedQrCode ?? storedMobile;

    if (mounted) {
      setState(() {
        _qrData = effectiveQr;
        _cardNo = effectiveCardNo;
        _isLoading = false;
      });
    }

    // Background sync with MyDD Points API
    if (accessToken != null && accessToken.isNotEmpty && !accessToken.startsWith('mydd_phone_')) {
      try {
        final profile = await MyDDAuthService.fetchUserProfile(accessToken: accessToken);
        if (profile != null) {
          final userDetails = profile['userDetails'];
          if (userDetails is List && userDetails.isNotEmpty) {
            final first = userDetails[0];
            if (first is Map<String, dynamic>) {
              final newUuid = first['userQRuuid']?.toString();
              final newQr = first['userQRCode']?.toString();
              if (newUuid != null && newUuid.isNotEmpty) {
                await prefs.setString('mydd_user_uuid', newUuid);
              }
              if (newQr != null && newQr.isNotEmpty) {
                await prefs.setString('mydd_qrcode', newQr);
              }
              if (mounted) {
                setState(() {
                  if (newUuid != null && newUuid.isNotEmpty) {
                    _qrData = newUuid;
                  }
                  if (newQr != null && newQr.isNotEmpty) {
                    _cardNo = newQr;
                  }
                });
              }
            }
          }
        }
      } catch (e) {
        debugPrint('[MyDdQrBottomSheet] Background sync error: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 12.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Drag handle at top
            Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(2),
              ),
            ),

            // Top Header: Title "Your QR Code" with close button
            Stack(
              alignment: Alignment.center,
              children: [
                const Center(
                  child: Text(
                    'Your QR Code',
                    style: TextStyle(
                      color: _purpleColor,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(
                        color: Color(0xFFF1F5F9),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        color: Color(0xFF475569),
                        size: 18,
                      ),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),

            // QR Code Container
            _isLoading
                ? const SizedBox(
                    height: 230,
                    child: Center(
                      child: CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(_purpleColor),
                      ),
                    ),
                  )
                : Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFF1F5F9), width: 1.5),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.04),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: QrImageView(
                      data: _qrData.isNotEmpty ? _qrData : 'MYDD_DEFAULT',
                      version: QrVersions.auto,
                      size: 230.0,
                      backgroundColor: Colors.white,
                      padding: EdgeInsets.zero,
                    ),
                  ),

            const SizedBox(height: 18),

            // Footer Subtitle: "* Collect Points"
            const Text(
              '* Collect Points',
              style: TextStyle(
                color: Colors.black87,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
