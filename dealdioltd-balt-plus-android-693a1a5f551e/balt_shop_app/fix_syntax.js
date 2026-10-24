const fs = require('fs');
const path = 'lib/edit_reel_screen.dart';
let content = fs.readFileSync(path, 'utf8');

const startMarker = '} else {\n      childWidget = Scaffold(\n                    offset: Offset(0, _slideController.value * 20),';
const index = content.indexOf(startMarker);

if (index !== -1) {
    const replacement = `} else {
      childWidget = Scaffold(
        backgroundColor: Colors.black,
        resizeToAvoidBottomInset: false,
        body: SafeArea(
          child: Stack(
            children: [
              // Landing Mode (Background)
              GestureDetector(
                onVerticalDragUpdate: (details) {
                  if (details.primaryDelta! < 0) {
                    _slideController.value -= details.primaryDelta! / MediaQuery.of(context).size.height;
                  }
                },
                onVerticalDragEnd: (details) {
                  if (details.primaryVelocity! < -300 || _slideController.value > 0.2) {
                    _slideController.forward();
                    setState(() => _isTimelineMode = true);
                  } else {
                    _slideController.reverse();
                  }
                },
                child: AnimatedBuilder(
                  animation: _slideController,
                  builder: (context, child) {
                    final scale = 1.0 - (_slideController.value * 0.4);
                    return Transform.translate(
                      offset: Offset(0, _slideController.value * 20),`;

    content = content.substring(0, index) + replacement + content.substring(index + startMarker.length);
    fs.writeFileSync(path, content, 'utf8');
    console.log("Successfully fixed the syntax corruption!");
} else {
    console.log("Could not find start marker.");
}
