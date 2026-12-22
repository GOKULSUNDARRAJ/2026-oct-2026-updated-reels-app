import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/instagram_sync_service.dart';

class InstagramSyncScreen extends StatefulWidget {
  const InstagramSyncScreen({super.key});

  @override
  State<InstagramSyncScreen> createState() => _InstagramSyncScreenState();
}

class _InstagramSyncScreenState extends State<InstagramSyncScreen> {
  InstagramConnectionStatus _status = const InstagramConnectionStatus();
  List<InstagramPendingReel> _pendingReels = [];
  bool _isLoading = true;
  bool _isSyncing = false;
  bool _isConnecting = false;
  String? _setupNotice;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    if (mounted) setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        InstagramSyncService.instance.fetchStatus(),
        InstagramSyncService.instance.fetchPendingReels(),
      ]);
      if (mounted) {
        setState(() {
          _status = results[0] as InstagramConnectionStatus;
          _pendingReels = results[1] as List<InstagramPendingReel>;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleConnectInstagram() async {
    if (_isConnecting) return;
    setState(() {
      _isConnecting = true;
      _setupNotice = null;
    });
    try {
      final resp = await InstagramSyncService.instance.fetchAuthUrl();
      if (resp['configured'] != true || resp['authUrl'] == null) {
        if (mounted) {
          setState(() {
            _setupNotice = (resp['message'] ??
                    'Add INSTAGRAM_APP_ID and INSTAGRAM_APP_SECRET to backend/.env on reels.cabera.com to activate automatic Instagram Reel sync.')
                .toString();
          });
        }
        return;
      }
      final uri = Uri.parse(resp['authUrl'].toString());
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open Instagram login page.'),
            backgroundColor: Color(0xFFEF0028),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceFirst('Exception: ', '')),
            backgroundColor: const Color(0xFFEF0028),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isConnecting = false);
    }
  }

  Future<void> _handleSyncNow() async {
    if (_isSyncing) return;
    setState(() => _isSyncing = true);
    try {
      final res = await InstagramSyncService.instance.syncNow();
      final imported = res['imported'] ?? 0;
      final pending = res['pending'] as List<InstagramPendingReel>? ?? [];
      if (mounted) {
        setState(() {
          _pendingReels = pending;
          _status = InstagramSyncService.instance.statusNotifier.value;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              imported > 0
                  ? 'Synced $imported new Instagram ${imported == 1 ? 'reel' : 'reels'}!'
                  : 'Already up to date — no new Instagram reels.',
            ),
            backgroundColor: const Color(0xFF059669),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceFirst('Exception: ', '')),
            backgroundColor: const Color(0xFFEF0028),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  Future<void> _handleDisconnect() async {
    await InstagramSyncService.instance.disconnect();
    await _loadAll();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Instagram account disconnected.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _dismissReel(InstagramPendingReel reel) async {
    await InstagramSyncService.instance.dismissPending(reel.id);
    if (mounted) {
      setState(() {
        _pendingReels.removeWhere((r) => r.id == reel.id);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.black, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Instagram Auto-Sync',
          style: TextStyle(color: Colors.black, fontSize: 18, fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.black87),
            onPressed: _loadAll,
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: RefreshIndicator(
        color: const Color(0xFFEF0028),
        onRefresh: _loadAll,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
          children: [
            _buildAutoSyncCard(),
            const SizedBox(height: 22),
            Row(
              children: [
                const Text(
                  'Auto-Synced Reels',
                  style: TextStyle(
                    color: Colors.black,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 8),
                if (_pendingReels.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF0028),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${_pendingReels.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Reels you post on Instagram appear here automatically. Tap any reel to open New reel, attach a deal, and publish.',
              style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
            ),
            const SizedBox(height: 12),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator(color: Color(0xFFEF0028))),
              )
            else if (_pendingReels.isEmpty)
              _buildEmptyPendingCard()
            else
              ..._pendingReels.map(_buildPendingReelCard),
          ],
        ),
      ),
    );
  }

  Widget _buildAutoSyncCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5E7EB)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  gradient: const LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [Color(0xFF833AB4), Color(0xFFFD1D1D), Color(0xFFFCB045)],
                  ),
                ),
                child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Direct Instagram Auto-Sync',
                      style: TextStyle(color: Colors.black, fontSize: 15.5, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _status.connected
                          ? 'Connected as @${_status.igUsername.isNotEmpty ? _status.igUsername : 'Instagram'}'
                          : 'Connect once — every Reel you post on Instagram arrives automatically',
                      style: TextStyle(
                        color: _status.connected ? const Color(0xFF059669) : const Color(0xFF64748B),
                        fontSize: 12.5,
                        fontWeight: _status.connected ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_status.connected) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.bolt_rounded, color: Color(0xFF059669), size: 18),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Auto-sync active (real-time + every 1 min)',
                      style: TextStyle(color: Color(0xFF065F46), fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                  Switch(
                    value: _status.autoSyncEnabled,
                    activeThumbColor: const Color(0xFFEF0028),
                    onChanged: (val) => InstagramSyncService.instance.setAutoSync(val).then((_) {
                      if (mounted) {
                        setState(() => _status = InstagramSyncService.instance.statusNotifier.value);
                      }
                    }),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isSyncing ? null : _handleSyncNow,
                    icon: _isSyncing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : const Icon(Icons.sync_rounded, size: 18),
                    label: Text(_isSyncing ? 'Checking Instagram...' : 'Check Now'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFEF0028),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  onPressed: _handleDisconnect,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.black87,
                    side: const BorderSide(color: Color(0xFFD1D5DB)),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Disconnect', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ] else ...[
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isConnecting ? null : _handleConnectInstagram,
                icon: _isConnecting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.link_rounded, size: 19),
                label: Text(_isConnecting ? 'Opening Instagram...' : 'Connect Instagram Business Account'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEF0028),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            if (!_status.oauthConfigured || _setupNotice != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF7ED),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFED7AA)),
                ),
                child: Text(
                  _setupNotice ??
                      'Waiting for Meta App keys: add INSTAGRAM_APP_ID & INSTAGRAM_APP_SECRET to backend/.env on reels.cabera.com so shops can connect and auto-sync Reels directly.',
                  style: const TextStyle(color: Color(0xFF9A3412), fontSize: 12, height: 1.4),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyPendingCard() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        children: [
          const Icon(Icons.video_library_outlined, size: 42, color: Color(0xFFCBD5E1)),
          const SizedBox(height: 10),
          const Text(
            'No new Instagram reels waiting',
            style: TextStyle(color: Colors.black87, fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 5),
          Text(
            _status.connected
                ? 'Post a Reel on @${_status.igUsername} and it will automatically arrive here ready for you to add a deal and publish.'
                : 'Connect your Instagram Business/Creator account above — any Reel you post on Instagram will automatically arrive here.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF64748B), fontSize: 12.5, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingReelCard(InstagramPendingReel reel) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 78,
              height: 112,
              color: const Color(0xFF111827),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (reel.thumbnailUrl.startsWith('http'))
                    CachedNetworkImage(
                      imageUrl: reel.thumbnailUrl,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => const Icon(Icons.play_circle_outline, color: Colors.white54, size: 32),
                    )
                  else
                    const Icon(Icons.play_circle_outline, color: Colors.white54, size: 32),
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'Instagram',
                        style: TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  reel.caption.isNotEmpty
                      ? reel.caption
                      : 'New Instagram Reel',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.black87,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          await InstagramSyncService.instance.openInPublishReelScreen(
                            context,
                            remoteVideoUrl: reel.videoUrl,
                            thumbnailUrl: reel.thumbnailUrl,
                            caption: reel.caption,
                            instagramPendingId: reel.id,
                          );
                          if (mounted) await _loadAll();
                        },
                        icon: const Icon(Icons.publish_rounded, size: 17),
                        label: const Text('Review & Publish'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFEF0028),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: () => _dismissReel(reel),
                      icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B), size: 20),
                      tooltip: 'Dismiss',
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFFF3F4F6),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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
}
