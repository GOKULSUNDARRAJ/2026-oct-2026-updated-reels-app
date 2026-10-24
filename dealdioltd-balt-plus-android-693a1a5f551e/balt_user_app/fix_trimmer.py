import re

def fix():
    with open('lib/edit_reel_screen.dart', 'r', encoding='utf-8') as f:
        content = f.read()

    # Find the _buildAudioTrimmerScreen block
    # We will use simple string matching to find the start and end.
    start_idx = content.find("  Widget _buildAudioTrimmerScreen() {")
    if start_idx == -1:
        print("Could not find _buildAudioTrimmerScreen")
        return
        
    # Find the matching closing brace for this method
    brace_count = 0
    end_idx = -1
    for i in range(start_idx, len(content)):
        if content[i] == '{':
            brace_count += 1
        elif content[i] == '}':
            brace_count -= 1
            if brace_count == 0:
                end_idx = i + 1
                break
                
    trimmer_code = content[start_idx:end_idx]
    
    # We need to extract the bottom section from trimmer_code
    # It starts after "// ── Bottom: Hint + Waveform Scrubber ──"
    # Actually, it starts from `children: [` under the bottom column.
    
    bottom_start_str = "children: [\n                  const Text(\n                    'Choose the part you want for your reel.',"
    bottom_idx = trimmer_code.find(bottom_start_str)
    if bottom_idx == -1:
        # Fallback search
        bottom_idx = trimmer_code.find("const Text(\n                    'Choose the part you want for your reel.',")
        if bottom_idx == -1:
            print("Could not find bottom section")
            return
            
    # Find the end of the children array for the Column
    # The bottom section ends roughly around `SizedBox( ... )` of waveform scrubber, then `]`, then `)`, then `)`
    # Since we know the end of trimmer_code is just closing brackets of the Stack and Scaffold:
    #                 ],
    #               ),
    #             ),
    #           ],
    #         ),
    #       ),
    #     );
    #   }
    # We just extract everything from `const Text( 'Choose...' )` up to the last `SizedBox( width: double.infinity, height: waveformHeight + 12 ... )` block's end.
    
    # Alternatively, just use regex to capture the items inside `children: [...]` of that bottom Column.
    # The Column is inside a Positioned(bottom: 40).
    bottom_col_pattern = r"// ── Bottom: Hint \+ Waveform Scrubber ──.*?Positioned.*?Column\(\s*children: \[\s*(const Text\(\s*'Choose the part you want for your reel\.',.*?)\s*\],\s*\)\s*,\s*\)\s*,\s*\]\s*,\s*\)\s*,\s*\)\s*;\s*\}"
    match_bottom = re.search(bottom_col_pattern, trimmer_code, re.DOTALL)
    if not match_bottom:
        print("Regex match failed")
        return
        
    bottom_content = match_bottom.group(1)
    
    new_panel = """  Widget _buildAudioTrimmerPanelWidget() {
    const double waveformHeight = 72.0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Column(
        children: [
          // Drag Handle
          GestureDetector(
            onTap: () {
              _catalogPlayer?.pause().catchError((_) {});
              _trimScrollController.removeListener(_trimScrollListener);
              setState(() {
                _isAudioTrimmerOpen = false;
                _isMusicOpen = true;
              });
            },
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Top Row: Back, Album Info, Done
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Back Button
              GestureDetector(
                onTap: () {
                  _catalogPlayer?.pause().catchError((_) {});
                  _trimScrollController.removeListener(_trimScrollListener);
                  setState(() {
                    _isAudioTrimmerOpen = false;
                    _isMusicOpen = true;
                  });
                },
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: const BoxDecoration(
                    color: Colors.white10,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 20),
                ),
              ),

              // Album Info
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: _selectedAudioImageUrl != null && _selectedAudioImageUrl!.isNotEmpty
                          ? Image.network(
                              _selectedAudioImageUrl!,
                              width: 54,
                              height: 54,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                width: 54,
                                height: 54,
                                color: Colors.white12,
                                child: const Icon(Icons.music_note, color: Colors.white54, size: 28),
                              ),
                            )
                          : Container(
                              width: 54,
                              height: 54,
                              color: Colors.white12,
                              child: const Icon(Icons.music_note, color: Colors.white54, size: 28),
                            ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _selectedAudioName ?? '',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (_selectedAudioArtist != null)
                      Text(
                        _selectedAudioArtist!,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontWeight: FontWeight.w500,
                          fontSize: 12,
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),

              // Done Button
              GestureDetector(
                onTap: () {
                  _catalogPlayer?.pause().catchError((_) {});
                  _trimScrollController.removeListener(_trimScrollListener);
                  
                  final double songDurationSeconds = _audioDuration == Duration.zero
                      ? 30.0
                      : _audioDuration.inMilliseconds / 1000.0;
                  final double cropStartSec = _audioTrimStart * songDurationSeconds;
                  final double cropDurationSec = _videoController?.value.duration.inSeconds.toDouble() ?? 15.0;

                  final clipId = 'audio_${DateTime.now().millisecondsSinceEpoch}';
                  final newClip = AudioClip(
                    id: clipId,
                    audioName: _selectedAudioName ?? 'Trimmed Audio',
                    artistName: _selectedAudioArtist ?? 'Unknown Artist',
                    imageUrl: _selectedAudioImageUrl,
                    audioUrl: _selectedAudioUrl!,
                    startTime: _playheadTime,
                    sourceDuration: _audioDuration == Duration.zero ? const Duration(seconds: 30) : _audioDuration,
                    trimStart: Duration(milliseconds: (cropStartSec * 1000).round()),
                    duration: Duration(milliseconds: (cropDurationSec * 1000).round()),
                    audioPlayer: AudioPlayer(),
                  );

                  newClip.audioPlayer.setAudioContext(AudioContext(
                    android: const AudioContextAndroid(
                      contentType: AndroidContentType.music,
                      usageType: AndroidUsageType.media,
                      audioFocus: AndroidAudioFocus.none,
                    ),
                    iOS: AudioContextIOS(
                      category: AVAudioSessionCategory.ambient,
                      options: const {},
                    ),
                  )).catchError((_) {});

                  setState(() {
                    newClip.isDownloading = true;
                    _audioClips.add(newClip);
                    _selectedAudioClipId = clipId;
                    _isAudioTrimmerOpen = false;
                    _isMusicOpen = false;
                    if (!_isTimelineMode) _slideController.reverse();
                  });

                  _getOrCreateCachedAudio(_selectedAudioUrl!).then((localPath) {
                    setState(() {
                      newClip.localPath = localPath;
                      newClip.isDownloading = false;
                    });
                    _syncAudioTracks();
                  }).catchError((e) {
                    setState(() {
                      newClip.isDownloading = false;
                    });
                    _syncAudioTracks();
                  });
                },
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  child: Text(
                    'Done',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const Spacer(),
          
"""
    new_panel += "          " + bottom_content + "\n        ],\n      ),\n    );\n  }"

    # Replace the trimmer code
    content = content.replace(trimmer_code, new_panel)
    
    # Fix the build method childWidget assignment
    build_pattern = r"    // ── Audio Clip Trimmer Screen ──\s*if \(_isAudioTrimmerOpen\) \{\s*childWidget = _buildAudioTrimmerScreen\(\);\s*\} else \{\s*childWidget = Scaffold\("
    content = re.sub(build_pattern, "    childWidget = Scaffold(", content)
    
    # Since we removed the "if/else", we have an extra closing brace at the end of build method?
    # No, the if/else wraps the ENTIRE childWidget = Scaffold(...).
    # Wait, the `childWidget = Scaffold(...)` is HUGE. It ends right before `return PopScope`.
    # Let's check how it ends.
    # We should just replace:
    # "if (_isAudioTrimmerOpen) {\n      childWidget = _buildAudioTrimmerScreen();\n    } else {\n      childWidget = Scaffold("
    # with
    # "childWidget = Scaffold("
    # And then we need to find the matching '}' for that 'else' block and remove it.
    
    build_start_idx = content.find("childWidget = Scaffold(")
    if build_start_idx != -1:
        # Search backwards for the if/else
        test_str = content[build_start_idx-200:build_start_idx]
        if "} else {" in test_str:
            print("Found the else block, now removing the closing brace...")
            # We know childWidget = Scaffold( ... ); is the only statement in the else block.
            # It ends around `return PopScope(...)`
            pop_scope_idx = content.find("    return PopScope(", build_start_idx)
            if pop_scope_idx != -1:
                # the brace is right before return PopScope.
                # Look for `    }`
                brace_idx = content.rfind("}", build_start_idx, pop_scope_idx)
                if brace_idx != -1:
                    content = content[:brace_idx] + content[brace_idx+1:]
                    
    # Fix Positioned bottom stack check
    content = content.replace("if (_isTimelineMode || _isMusicOpen)", "if (_isTimelineMode || _isMusicOpen || _isAudioTrimmerOpen)")
    
    # Insert _buildAudioTrimmerPanelWidget into the Stack
    # Look for child: _isMusicOpen
    music_open_idx = content.find("child: _isMusicOpen")
    if music_open_idx != -1:
        replacement = """child: _isAudioTrimmerOpen
                        ? Container(
                            height: MediaQuery.of(context).size.height * 0.55,
                            color: Colors.black,
                            child: _buildAudioTrimmerPanelWidget(),
                          )
                        : _isMusicOpen"""
        content = content.replace("child: _isMusicOpen", replacement, 1)

    with open('lib/edit_reel_screen.dart', 'w', encoding='utf-8') as f:
        f.write(content)
        
    print("Success")

fix()
