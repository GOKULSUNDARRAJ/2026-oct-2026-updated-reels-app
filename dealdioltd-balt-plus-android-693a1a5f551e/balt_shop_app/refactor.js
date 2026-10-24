const fs = require('fs');

const path = 'lib/edit_reel_screen.dart';
let content = fs.readFileSync(path, 'utf8');

const startMarker = '            // Timeline Mode (Foreground sliding panel)';
const endMarker = '    return PopScope(';

const startIndex = content.indexOf(startMarker);
const endIndex = content.indexOf(endMarker, startIndex);

if (startIndex !== -1 && endIndex !== -1) {
    const part1 = content.substring(0, startIndex);
    const part2 = content.substring(endIndex);
    const replacement = '          ],\n        ),\n      ),\n    );\n  }\n\n';
    
    content = part1 + replacement + part2;
    fs.writeFileSync(path, content, 'utf8');
    console.log('Successfully removed SlideTransition.');
} else {
    console.log('Could not find markers.');
}
