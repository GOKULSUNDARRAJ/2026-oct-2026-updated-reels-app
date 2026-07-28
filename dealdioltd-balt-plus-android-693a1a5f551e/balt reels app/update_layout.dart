
import 'dart:io';

void main() {
  var file = File('lib/edit_reel_screen.dart');
  var content = file.readAsStringSync();

  content = content.replaceAll(RegExp(r'    \} else if \(_isMusicOpen\) \{.*?    \} else \{', dotAll: true), '    } else {');

  var old_timeline_block = '''                if (_isTimelineMode)
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: SafeArea(
                      child: Container(
                        color: Colors.black,
                        padding: const EdgeInsets.only(bottom: 20),
                        child: Column(''';

  var new_timeline_block = '''                if (_isTimelineMode || _isMusicOpen)
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: SafeArea(
                      child: _isMusicOpen
                        ? Container(
                            height: MediaQuery.of(context).size.height * 0.55,
                            decoration: const BoxDecoration(
                              color: Color(0xFF151517),
                              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                            ),
                            child: Column(
                              children: [
                                Expanded(child: _buildMusicPanelWidget()),
                                if (_selectedAudioName != null) _buildMiniPlayerBar(),
                              ],
                            ),
                          )
                        : Container(
                            color: Colors.black,
                            padding: const EdgeInsets.only(bottom: 20),
                            child: Column(''';
  content = content.replaceAll(old_timeline_block, new_timeline_block);

  var old_music_btn = '''        _buildBottomTool(Icons.music_note, 'Music', onTap: () => setState(() => _isMusicOpen = true)),''';
  var new_music_btn = '''        _buildBottomTool(Icons.music_note, 'Music', onTap: () {
          _slideController.forward();
          setState(() => _isMusicOpen = true);
        }),''';
  content = content.replaceAll(old_music_btn, new_music_btn);

  var old_pop = '''        } else if (_isMusicOpen) {
          setState(() {
            _isMusicOpen = false;
          });''';
  var new_pop = '''        } else if (_isMusicOpen) {
          setState(() {
            _isMusicOpen = false;
            if (!_isTimelineMode) _slideController.reverse();
          });''';
  content = content.replaceAll(old_pop, new_pop);

  var old_close1 = '''              setState(() {
                _isMusicOpen = false;
              });''';
  var new_close1 = '''              setState(() {
                _isMusicOpen = false;
                if (!_isTimelineMode) _slideController.reverse();
              });''';
  content = content.replaceAll(old_close1, new_close1);

  var old_add_audio = '''      _isMusicOpen = false;
    });''';
  var new_add_audio = '''      _isMusicOpen = false;
      if (!_isTimelineMode) _slideController.reverse();
    });''';
  // replace first occurrence roughly (actually replacing all occurrences is fine since the context is correct)
  content = content.replaceFirst(old_add_audio, new_add_audio);

  var old_tl_audio = '''                          _isMusicOpen = false;
                        });''';
  var new_tl_audio = '''                          _isMusicOpen = false;
                          if (!_isTimelineMode) _slideController.reverse();
                        });''';
  content = content.replaceAll(old_tl_audio, new_tl_audio);

  file.writeAsStringSync(content);
  print('Done');
}

