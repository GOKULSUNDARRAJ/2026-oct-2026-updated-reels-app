
import 'dart:io';

void main() {
  var file = File('lib/edit_reel_screen.dart');
  var lines = file.readAsLinesSync();
  int braceCount = 0;
  for (int i = 0; i < lines.length; i++) {
    var line = lines[i];
    for (int j = 0; j < line.length; j++) {
      if (line[j] == '{') braceCount++;
      if (line[j] == '}') braceCount--;
    }
    if (braceCount == 0) {
      print('Brace count reached 0 at line ');
    }
  }
}

