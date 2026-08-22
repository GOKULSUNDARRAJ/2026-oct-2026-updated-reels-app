import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../home_screen.dart';
import '../login_screen.dart';
import '../services/reel_upload_manager.dart';

class ReelUploadProgressBanner extends StatelessWidget {
  const ReelUploadProgressBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<UploadTaskInfo>>(
      valueListenable: ReelUploadManager.instance.activeUploadsNotifier,
      builder: (context, activeUploads, _) {
        if (activeUploads.isEmpty) {
          return const SizedBox.shrink();
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: activeUploads.map((task) => _UploadItemCard(task: task)).toList(),
        );
      },
    );
  }
}

class _UploadItemCard extends StatelessWidget {
  final UploadTaskInfo task;

  const _UploadItemCard({required this.task});

  Widget _buildThumbnail() {
    Widget img;
    if (task.thumbnailBytes != null && task.thumbnailBytes!.isNotEmpty) {
      img = Image.memory(task.thumbnailBytes!, fit: BoxFit.cover);
    } else if (task.customCoverPath != null &&
        task.customCoverPath!.isNotEmpty &&
        File(task.customCoverPath!).existsSync()) {
      img = Image.file(File(task.customCoverPath!), fit: BoxFit.cover);
    } else if (task.videoClips != null &&
        task.videoClips!.isNotEmpty &&
        task.videoClips!.first['thumbnailBytes'] is Uint8List) {
      img = Image.memory(task.videoClips!.first['thumbnailBytes'] as Uint8List, fit: BoxFit.cover);
    } else {
      img = Container(
        color: const Color(0xFF2A2A2E),
        child: const Center(
          child: Icon(Icons.video_library_rounded, color: Colors.white38, size: 20),
        ),
      );
    }

    return Container(
      width: 44,
      height: 56,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.white24, width: 0.8),
      ),
      child: img,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isFailed = task.status == UploadStatus.failed;
    final bool isCompleted = task.status == UploadStatus.completed;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.fromLTRB(14, 4, 14, 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF121418),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isFailed
              ? Colors.redAccent.withOpacity(0.6)
              : (isCompleted ? Colors.greenAccent.withOpacity(0.5) : Colors.white12),
          width: 1.0,
        ),
        boxShadow: const [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: InkWell(
        onTap: isFailed
            ? () {
                debugPrint("LOGCAT_DEBUG_UPLOAD: [Retry] Card tapped for retry taskId: ${task.id}");
                ReelUploadManager.instance.retryUpload(task.id);
              }
            : null,
        borderRadius: BorderRadius.circular(10),
        child: Row(
          children: [
            // Left: Reel 9:16 Thumbnail
            _buildThumbnail(),
            const SizedBox(width: 12),

            // Middle & Right: Status Text and Real-time Progress Bar / Retry Action
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          isFailed ? 'Upload failed. Tap to retry.' : task.statusMessage,
                          style: TextStyle(
                            color: isFailed
                                ? Colors.redAccent
                                : (isCompleted ? Colors.greenAccent : Colors.white),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isCompleted)
                        const Icon(Icons.check_circle_rounded, color: Colors.greenAccent, size: 16)
                      else if (isFailed)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _RetryUploadButton(task: task),
                            const SizedBox(width: 6),
                            _CancelUploadButton(task: task),
                          ],
                        )
                      else
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${(task.progress * 100).clamp(0, 100).toInt()}%',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(width: 8),
                            _CancelUploadButton(task: task),
                          ],
                        ),
                    ],
                  ),
                if (!isCompleted && !isFailed) ...[
                  const SizedBox(height: 8),
                  // Horizontal Instagram-style Progress Bar
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: SizedBox(
                      height: 3.5,
                      child: TweenAnimationBuilder<double>(
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOut,
                        tween: Tween<double>(
                          begin: 0.0,
                          end: task.progress.clamp(0.0, 1.0),
                        ),
                        builder: (context, animatedValue, _) {
                          return LinearProgressIndicator(
                            value: animatedValue,
                            backgroundColor: const Color(0xFF2C2C2E),
                            valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFE9610B)),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
    );
  }
}

class _RetryUploadButton extends StatelessWidget {
  final UploadTaskInfo task;
  const _RetryUploadButton({required this.task});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          debugPrint("LOGCAT_DEBUG_UPLOAD: [Retry] User clicked Retry button on upload banner for taskId: ${task.id}");
          ReelUploadManager.instance.retryUpload(task.id);
        },
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFFE9610B).withOpacity(0.15),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFFE9610B), width: 0.9),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Icon(Icons.refresh_rounded, color: Color(0xFFE9610B), size: 13),
              SizedBox(width: 3),
              Text(
                'Retry',
                style: TextStyle(
                  color: Color(0xFFE9610B),
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CancelUploadButton extends StatelessWidget {
  final UploadTaskInfo task;
  const _CancelUploadButton({required this.task});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          debugPrint("LOGCAT_DEBUG_UPLOAD: [Cancel] User clicked Cancel button on upload banner for taskId: ${task.id}");
          ReelUploadManager.instance.cancelUploadAndPurgeLocal(task.id, task.feedItemId);
        },
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.08),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.white24, width: 0.8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Icon(Icons.close_rounded, color: Colors.white70, size: 13),
              SizedBox(width: 2),
              Text(
                'Cancel',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LogoutButton extends StatefulWidget {
  const _LogoutButton();

  @override
  State<_LogoutButton> createState() => _LogoutButtonState();
}

class _LogoutButtonState extends State<_LogoutButton> {
  bool _isLoggingOut = false;

  Future<void> _handleLogout() async {
    if (_isLoggingOut) return;
    setState(() => _isLoggingOut = true);

    debugPrint("LOGCAT_DEBUG_UPLOAD: [Logout] User tapped Logout from failed upload banner");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [Logout] Stopping active uploads and clearing upload manager");
    debugPrint("LOGCAT_DEBUG_UPLOAD: [Logout] Signing out currentUser: ${FirebaseAuth.instance.currentUser?.email}");

    try {
      // 1. Stop any active / background upload tasks and clear upload manager
      ReelUploadManager.instance.cancelAllUploads();

      // 2. Clear authentication / session data and local cache
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
      await ReelsCacheManager.instance.emptyCache();

      // 3. Sign out from Firebase
      await FirebaseAuth.instance.signOut();

      // 4. Clear global notifiers
      HomeScreen.newPostNotifier.value = null;
      HomeScreen.globalDeletedPostNotifier.value = null;
      debugPrint("LOGCAT_DEBUG_UPLOAD: [Logout] Session & cache cleared successfully");
    } catch (e) {
      debugPrint("LOGCAT_DEBUG_UPLOAD: [Logout] Error during logout: $e");
    }

    if (!mounted) return;

    // 5. Navigate to Login screen
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen(initialIsSignUp: false)),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _isLoggingOut ? null : _handleLogout,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.redAccent.withOpacity(0.15),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.redAccent.withOpacity(0.5), width: 1),
          ),
          child: _isLoggingOut
              ? const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.redAccent),
                  ),
                )
              : const Text(
                  'Logout',
                  style: TextStyle(
                    color: Colors.redAccent,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
        ),
      ),
    );
  }
}
