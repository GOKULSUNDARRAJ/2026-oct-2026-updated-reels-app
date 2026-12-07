import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../mydd_auth_service.dart';

/// SPAR Friend Referral ("Invite friends") screen.
/// Fetches live referral link, code, message, and steps strictly from SPAR API:
/// - POST secure/getAgentRecommendFriend (when opened from a store card with agentId)
/// - POST secure/getReferFriend (fallback general referral API)
class InviteFriendsScreen extends StatefulWidget {
  final String? agentId;
  final String? storeName;
  final String? accessToken;

  const InviteFriendsScreen({
    super.key,
    this.agentId,
    this.storeName,
    this.accessToken,
  });

  @override
  State<InviteFriendsScreen> createState() => _InviteFriendsScreenState();
}

class _InviteFriendsScreenState extends State<InviteFriendsScreen> {
  bool _isLoading = true;
  bool _hasError = false;
  bool _linkCopied = false;
  bool _codeCopied = false;
  bool _showQr = false;
  Map<String, dynamic>? _referData;

  @override
  void initState() {
    super.initState();
    _loadReferralData();
  }

  Future<void> _loadReferralData() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _hasError = false;
      });
    }
    final data = await MyDDAuthService.fetchReferFriend(
      agentId: widget.agentId,
      accessToken: widget.accessToken,
    );
    if (!mounted) return;
    setState(() {
      _referData = data;
      _isLoading = false;
      _hasError = data == null;
    });
  }

  String _str(String key) {
    final v = _referData?[key];
    if (v == null) return '';
    final s = v.toString().trim();
    return s.toLowerCase() == 'null' ? '' : s;
  }

  String get _shareUrl {
    final u = _str('referralShareURL');
    if (u.isNotEmpty) return u;
    final u2 = _str('referralURL');
    if (u2.isNotEmpty) return u2;
    return _str('shareURL');
  }
  String get _referralCode => _str('referralCode');
  String get _referralText => _str('referralText');
  String get _referTitle => _str('referTitle');
  String get _referDescription => _str('referDescription');
  String get _referEarnings => _str('referEarnings');
  String get _referBalanceText => _str('referBalanceText');
  String get _earned => _str('earned');
  String get _agentName => _str('agentName').isNotEmpty ? _str('agentName') : (widget.storeName ?? '').trim();

  List<Map<String, String>> get _keyInformation {
    final raw = _referData?['keyInformation'];
    if (raw is! List) return const [];
    final items = <Map<String, String>>[];
    for (final entry in raw) {
      if (entry is Map) {
        final title = (entry['keyTitle'] ?? '').toString().trim();
        final desc = (entry['keyDescription'] ?? '').toString().trim();
        if (title.isNotEmpty || desc.isNotEmpty) {
          items.add({'title': title, 'description': desc});
        }
      }
    }
    return items;
  }

  /// Exact SPAR share payload format from Refer_FriendActivity.kt:
  /// "${referralText}\n${referralShareURL}"
  String get _fullSharePayload {
    final txt = _referralText;
    final url = _shareUrl;
    if (txt.isNotEmpty && url.isNotEmpty) {
      return '$txt\n$url';
    }
    if (url.isNotEmpty) return url;
    return txt;
  }

  Future<void> _copyLink() async {
    final url = _shareUrl;
    if (url.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    setState(() => _linkCopied = true);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Referral link copied to clipboard'),
        backgroundColor: Color(0xFF3B1178),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _linkCopied = false);
    });
  }

  Future<void> _copyCode() async {
    final code = _referralCode;
    if (code.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    setState(() => _codeCopied = true);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Referral code $code copied'),
        backgroundColor: const Color(0xFF3B1178),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _codeCopied = false);
    });
  }

  Future<void> _shareSystem() async {
    final payload = _fullSharePayload;
    if (payload.isEmpty) return;
    await Share.share(payload);
  }

  Future<void> _shareWhatsApp() async {
    final payload = _fullSharePayload;
    if (payload.isEmpty) return;
    final uri = Uri.parse('https://wa.me/?text=${Uri.encodeComponent(payload)}');
    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        await Share.share(payload);
      }
    } catch (_) {
      await Share.share(payload);
    }
  }

  Future<void> _shareMessages() async {
    final payload = _fullSharePayload;
    if (payload.isEmpty) return;
    final uri = Uri(scheme: 'sms', queryParameters: {'body': payload});
    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        await Share.share(payload);
      }
    } catch (_) {
      await Share.share(payload);
    }
  }

  String _displayLink(String url) {
    return url.replaceFirst(RegExp(r'^https?://'), '');
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F1FB),
        body: SafeArea(
          child: Column(
            children: [
              // Top bar: Back arrow + "Invite friends"
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 16, 4),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(
                        Icons.arrow_back_rounded,
                        color: Color(0xFF231340),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Expanded(
                      child: Text(
                        'Invite friends',
                        style: TextStyle(
                          color: Color(0xFF231340),
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    if (!_isLoading && _shareUrl.isNotEmpty)
                      TextButton.icon(
                        onPressed: () => setState(() => _showQr = !_showQr),
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFF4C1D95),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          backgroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: const BorderSide(color: Color(0xFFE4DCF5)),
                          ),
                        ),
                        icon: Icon(
                          _showQr ? Icons.close_rounded : Icons.qr_code_2_rounded,
                          size: 16,
                        ),
                        label: Text(
                          _showQr ? 'Hide QR' : 'QR Code',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                  ],
                ),
              ),

              Expanded(
                child: _isLoading
                    ? const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(
                              color: Color(0xFF4C1D95),
                              strokeWidth: 2.8,
                            ),
                            SizedBox(height: 14),
                            Text(
                              'Loading referral details...',
                              style: TextStyle(
                                color: Color(0xFF5B5270),
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      )
                    : _hasError
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 28),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 64,
                                    height: 64,
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: const Color(0xFFE4DCF5)),
                                    ),
                                    child: const Icon(
                                      Icons.wifi_off_rounded,
                                      color: Color(0xFF6D28D9),
                                      size: 28,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  const Text(
                                    'Could not load referral details',
                                    style: TextStyle(
                                      color: Color(0xFF231340),
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'Unable to reach MyDD Points right now. Please try again.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Color(0xFF6B6380),
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  ElevatedButton.icon(
                                    onPressed: _loadReferralData,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF3B1178),
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                                    ),
                                    icon: const Icon(Icons.refresh_rounded, size: 18),
                                    label: const Text('Retry', style: TextStyle(fontWeight: FontWeight.w700)),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _loadReferralData,
                            color: const Color(0xFF4C1D95),
                            child: SingleChildScrollView(
                              physics: const AlwaysScrollableScrollPhysics(
                                parent: BouncingScrollPhysics(),
                              ),
                              padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  // Hero illustration matching reference design
                                  _buildHeroIllustration(),
                                  const SizedBox(height: 14),

                                  // Headline
                                  Text(
                                    _referTitle.isNotEmpty
                                        ? _referTitle
                                        : 'Good things are\nbetter shared',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Color(0xFF231340),
                                      fontSize: 27,
                                      fontWeight: FontWeight.w900,
                                      height: 1.15,
                                      letterSpacing: -0.5,
                                    ),
                                  ),
                                  const SizedBox(height: 10),

                                  // Store badge if present from SPAR API
                                  if (_agentName.isNotEmpty) ...[
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEDE9FE),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.storefront_rounded,
                                            size: 14,
                                            color: Color(0xFF5B21B6),
                                          ),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              _agentName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Color(0xFF4C1D95),
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                  ],

                                  // Live SPAR description
                                  if (_referDescription.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 12),
                                      child: Text(
                                        _referDescription,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Color(0xFF6B6380),
                                          fontSize: 13.5,
                                          height: 1.4,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),

                                  // Live earned / balance pill if returned by SPAR API
                                  if (_earned.isNotEmpty || _referBalanceText.isNotEmpty) ...[
                                    const SizedBox(height: 10),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFDCFCE7),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        [
                                          if (_earned.isNotEmpty) 'Earned: $_earned',
                                          if (_referBalanceText.isNotEmpty) _referBalanceText,
                                        ].join(' • '),
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Color(0xFF166534),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],

                                  const SizedBox(height: 18),

                                  // Expandable live QR code card (for SPAR's QR scan referral flow)
                                  if (_showQr && _shareUrl.isNotEmpty) ...[
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(18),
                                      margin: const EdgeInsets.only(bottom: 14),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(color: const Color(0xFFEBE6F7)),
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(0xFF231340).withOpacity(0.04),
                                            blurRadius: 12,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: Column(
                                        children: [
                                          const Text(
                                            'Scan to join with your invite',
                                            style: TextStyle(
                                              color: Color(0xFF231340),
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 12),
                                          Container(
                                            padding: const EdgeInsets.all(10),
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              borderRadius: BorderRadius.circular(14),
                                              border: Border.all(color: const Color(0xFFE4DCF5)),
                                            ),
                                            child: QrImageView(
                                              data: _shareUrl,
                                              version: QrVersions.auto,
                                              size: 160,
                                              backgroundColor: Colors.white,
                                              eyeStyle: const QrEyeStyle(
                                                eyeShape: QrEyeShape.square,
                                                color: Color(0xFF231340),
                                              ),
                                              dataModuleStyle: const QrDataModuleStyle(
                                                dataModuleShape: QrDataModuleShape.square,
                                                color: Color(0xFF231340),
                                              ),
                                            ),
                                          ),
                                          if (_referralCode.isNotEmpty) ...[
                                            const SizedBox(height: 10),
                                            Text(
                                              'Code: $_referralCode',
                                              style: const TextStyle(
                                                color: Color(0xFF4C1D95),
                                                fontSize: 13,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 1.0,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],

                                  // Card 1: Share your invite link
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(color: const Color(0xFFEBE6F7)),
                                      boxShadow: [
                                        BoxShadow(
                                          color: const Color(0xFF231340).withOpacity(0.04),
                                          blurRadius: 14,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Share your invite link',
                                          style: TextStyle(
                                            color: Color(0xFF231340),
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(height: 12),

                                        // Live SPAR referral URL bar + Copy link pill
                                        if (_shareUrl.isNotEmpty)
                                          Container(
                                            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF6F4FC),
                                              borderRadius: BorderRadius.circular(14),
                                              border: Border.all(color: const Color(0xFFECE7F8)),
                                            ),
                                            child: Row(
                                              children: [
                                                const Icon(
                                                  Icons.link_rounded,
                                                  color: Color(0xFF4C1D95),
                                                  size: 20,
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    _displayLink(_shareUrl),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color: Color(0xFF231340),
                                                      fontSize: 13.5,
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                InkWell(
                                                  onTap: _copyLink,
                                                  borderRadius: BorderRadius.circular(20),
                                                  child: Container(
                                                    padding: const EdgeInsets.symmetric(
                                                      horizontal: 12,
                                                      vertical: 7,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: Colors.white,
                                                      borderRadius: BorderRadius.circular(20),
                                                      border: Border.all(
                                                        color: _linkCopied
                                                            ? const Color(0xFF16A34A)
                                                            : const Color(0xFFC4B5FD),
                                                        width: 1.2,
                                                      ),
                                                    ),
                                                    child: Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        Icon(
                                                          _linkCopied
                                                              ? Icons.check_rounded
                                                              : Icons.copy_rounded,
                                                          size: 14,
                                                          color: _linkCopied
                                                              ? const Color(0xFF16A34A)
                                                              : const Color(0xFF4C1D95),
                                                        ),
                                                        const SizedBox(width: 5),
                                                        Text(
                                                          _linkCopied ? 'Copied' : 'Copy link',
                                                          style: TextStyle(
                                                            color: _linkCopied
                                                                ? const Color(0xFF16A34A)
                                                                : const Color(0xFF4C1D95),
                                                            fontSize: 12.5,
                                                            fontWeight: FontWeight.w700,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),

                                        // Live SPAR referral code pill
                                        if (_referralCode.isNotEmpty) ...[
                                          const SizedBox(height: 10),
                                          InkWell(
                                            onTap: _copyCode,
                                            borderRadius: BorderRadius.circular(12),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 12,
                                                vertical: 9,
                                              ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFFAF8FF),
                                                borderRadius: BorderRadius.circular(12),
                                                border: Border.all(color: const Color(0xFFE9E2FA)),
                                              ),
                                              child: Row(
                                                children: [
                                                  const Icon(
                                                    Icons.confirmation_number_outlined,
                                                    size: 16,
                                                    color: Color(0xFF6D28D9),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  const Text(
                                                    'Referral code:',
                                                    style: TextStyle(
                                                      color: Color(0xFF6B6380),
                                                      fontSize: 12.5,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Expanded(
                                                    child: Text(
                                                      _referralCode,
                                                      style: const TextStyle(
                                                        color: Color(0xFF231340),
                                                        fontSize: 13.5,
                                                        fontWeight: FontWeight.w800,
                                                        letterSpacing: 0.8,
                                                      ),
                                                    ),
                                                  ),
                                                  Icon(
                                                    _codeCopied
                                                        ? Icons.check_circle_rounded
                                                        : Icons.copy_rounded,
                                                    size: 15,
                                                    color: _codeCopied
                                                        ? const Color(0xFF16A34A)
                                                        : const Color(0xFF6D28D9),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],

                                        const SizedBox(height: 14),

                                        // Primary purple Invite friends button
                                        SizedBox(
                                          width: double.infinity,
                                          height: 48,
                                          child: ElevatedButton.icon(
                                            onPressed: _fullSharePayload.isNotEmpty ? _shareSystem : null,
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: const Color(0xFF3B1178),
                                              foregroundColor: Colors.white,
                                              disabledBackgroundColor: const Color(0xFFC4B5FD),
                                              elevation: 0,
                                              shape: RoundedRectangleBorder(
                                                borderRadius: BorderRadius.circular(13),
                                              ),
                                            ),
                                            icon: const Icon(Icons.ios_share_rounded, size: 19),
                                            label: const Text(
                                              'Invite friends',
                                              style: TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ),

                                        const SizedBox(height: 14),
                                        const Center(
                                          child: Text(
                                            'Share using your favourite app',
                                            style: TextStyle(
                                              color: Color(0xFF7B738F),
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 12),

                                        // 3 Quick Share Buttons: WhatsApp / Messages / More
                                        Row(
                                          children: [
                                            Expanded(
                                              child: _buildShareOptionTile(
                                                icon: Icons.chat_rounded,
                                                label: 'WhatsApp',
                                                onTap: _shareWhatsApp,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: _buildShareOptionTile(
                                                icon: Icons.chat_bubble_outline_rounded,
                                                label: 'Messages',
                                                onTap: _shareMessages,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: _buildShareOptionTile(
                                                icon: Icons.more_horiz_rounded,
                                                label: 'More',
                                                onTap: _shareSystem,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),

                                  // Card 2: How it works (strictly from SPAR API keyInformation)
                                  if (_keyInformation.isNotEmpty) ...[
                                    const SizedBox(height: 16),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(16),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(color: const Color(0xFFEBE6F7)),
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(0xFF231340).withOpacity(0.03),
                                            blurRadius: 12,
                                            offset: const Offset(0, 3),
                                          ),
                                        ],
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'How it works',
                                            style: TextStyle(
                                              color: Color(0xFF231340),
                                              fontSize: 15.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          const SizedBox(height: 14),
                                          ..._keyInformation.asMap().entries.map((entry) {
                                            final idx = entry.key;
                                            final item = entry.value;
                                            final title = item['title'] ?? '';
                                            final desc = item['description'] ?? '';
                                            final isLast = idx == _keyInformation.length - 1;
                                            return Column(
                                              children: [
                                                Row(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Container(
                                                      width: 30,
                                                      height: 30,
                                                      decoration: const BoxDecoration(
                                                        color: Color(0xFFDCFCE7),
                                                        shape: BoxShape.circle,
                                                      ),
                                                      alignment: Alignment.center,
                                                      child: Text(
                                                        '${idx + 1}',
                                                        style: const TextStyle(
                                                          color: Color(0xFF166534),
                                                          fontSize: 13.5,
                                                          fontWeight: FontWeight.w800,
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 12),
                                                    Expanded(
                                                      child: Padding(
                                                        padding: const EdgeInsets.only(top: 3),
                                                        child: Column(
                                                          crossAxisAlignment: CrossAxisAlignment.start,
                                                          children: [
                                                            if (title.isNotEmpty)
                                                              Text(
                                                                title,
                                                                style: const TextStyle(
                                                                  color: Color(0xFF231340),
                                                                  fontSize: 13.5,
                                                                  fontWeight: FontWeight.w700,
                                                                  height: 1.35,
                                                                ),
                                                              ),
                                                            if (desc.isNotEmpty) ...[
                                                              const SizedBox(height: 2),
                                                              Text(
                                                                desc,
                                                                style: const TextStyle(
                                                                  color: Color(0xFF6B6380),
                                                                  fontSize: 12.5,
                                                                  height: 1.35,
                                                                ),
                                                              ),
                                                            ],
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                if (!isLast)
                                                  const Padding(
                                                    padding: EdgeInsets.symmetric(vertical: 11),
                                                    child: Divider(
                                                      height: 1,
                                                      color: Color(0xFFF1EEF9),
                                                    ),
                                                  ),
                                              ],
                                            );
                                          }),
                                        ],
                                      ),
                                    ),
                                  ],

                                  // Bottom caption from SPAR API (referEarnings)
                                  if (_referEarnings.isNotEmpty) ...[
                                    const SizedBox(height: 16),
                                    Text(
                                      _referEarnings,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: Color(0xFF8C84A1),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildShareOptionTile({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: _fullSharePayload.isNotEmpty ? onTap : null,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFFCFBFF),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFEBE6F7)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: const Color(0xFF2E1A47), size: 22),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFF231340),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Friendly pastel three-friend & paper-plane illustration matching the Invite Friends UI reference
  Widget _buildHeroIllustration() {
    return SizedBox(
      height: 132,
      width: 280,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Dashed flight path behind avatars
          Positioned.fill(
            child: CustomPaint(
              painter: _PaperPlaneArcPainter(),
            ),
          ),
          // Left friend avatar (mint tint)
          Positioned(
            left: 14,
            top: 24,
            child: _buildFriendBubble(
              bgColor: const Color(0xFFD1FAE5),
              ringColor: const Color(0xFFA7F3D0),
              icon: Icons.face_3_rounded,
              iconColor: const Color(0xFF2E1065),
              size: 68,
            ),
          ),
          // Center friend avatar (lavender tint)
          Positioned(
            bottom: 4,
            child: _buildFriendBubble(
              bgColor: const Color(0xFFE9E2FC),
              ringColor: const Color(0xFFDDD6FE),
              icon: Icons.face_6_rounded,
              iconColor: const Color(0xFF3B1178),
              size: 74,
            ),
          ),
          // Right friend avatar (soft mint/lilac tint)
          Positioned(
            right: 14,
            top: 26,
            child: _buildFriendBubble(
              bgColor: const Color(0xFFE0F2FE),
              ringColor: const Color(0xFFBAE6FD),
              icon: Icons.face_4_rounded,
              iconColor: const Color(0xFF2E1065),
              size: 68,
            ),
          ),
          // Paper plane badge at top right-center
          Positioned(
            top: 8,
            right: 92,
            child: Transform.rotate(
              angle: -0.25,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFDDD6FE)),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF4C1D95).withOpacity(0.1),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.send_rounded,
                  size: 18,
                  color: Color(0xFF4C1D95),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFriendBubble({
    required Color bgColor,
    required Color ringColor,
    required IconData icon,
    required Color iconColor,
    required double size,
  }) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bgColor,
        shape: BoxShape.circle,
        border: Border.all(color: ringColor, width: 2),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF231340).withOpacity(0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Icon(icon, size: size * 0.54, color: iconColor),
    );
  }
}

class _PaperPlaneArcPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF9F8FC4)
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final path = Path()
      ..moveTo(size.width * 0.28, size.height * 0.36)
      ..quadraticBezierTo(size.width * 0.48, size.height * 0.14, size.width * 0.62, size.height * 0.22)
      ..quadraticBezierTo(size.width * 0.72, size.height * 0.28, size.width * 0.76, size.height * 0.36);

    for (final metric in path.computeMetrics()) {
      double distance = 0;
      const double dashLen = 5;
      const double gapLen = 5;
      while (distance < metric.length) {
        final next = (distance + dashLen).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashLen + gapLen;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
