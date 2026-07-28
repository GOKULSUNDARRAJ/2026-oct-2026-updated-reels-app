import 'package:flutter/material.dart';

class MainActivity extends StatelessWidget {
  const MainActivity({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Aruvi Home'),
        backgroundColor: const Color(0xFFE52125),
      ),
      body: const Center(
        child: Text(
          'Main Activity Placeholder\n(Music List goes here)',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white, fontSize: 18),
        ),
      ),
    );
  }
}
