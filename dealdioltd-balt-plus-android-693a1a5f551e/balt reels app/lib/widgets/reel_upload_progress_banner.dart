import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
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
          color: isFailed ? Colors.redAccent.withOpacity(0.6) : (isCompleted ? Colors.greenAccent.withOpacity(0.5) : Colors.white12),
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
        onTap: isFailed ? () => ReelUploadManager.instance.retryUpload(task.id) : null,
        borderRadius: BorderRadius.circular(12),
        child: Row(
          children: [
            // Left: Reel 9:16 Thumbnail
            _buildThumbnail(),
            const SizedBox(width: 12),

            // Middle & Right: Status Text and Real-time Progress Bar
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          task.statusMessage,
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
                        const Icon(Icons.replay_rounded, color: Colors.redAccent, size: 18)
                      else
                        Text(
                          '${(task.progress * 100).clamp(0, 100).toInt()}%',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Horizontal Instagram-style Progress Bar
                  if (!isCompleted && !isFailed)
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
              ),
            ),
          ],
        ),
      ),
    );
  }
}
