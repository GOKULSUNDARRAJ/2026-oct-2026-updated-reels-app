import 'package:flutter/material.dart';
import '../widgets/my_dd_qr_bottom_sheet.dart';

/// Screen wrapper for MyDdQrBottomSheet if accessed via Navigator
class MyDdCardScreen extends StatelessWidget {
  final String? initialQrData;
  final String? initialCardNo;

  const MyDdCardScreen({
    Key? key,
    this.initialQrData,
    this.initialCardNo,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black54,
      body: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: MyDdQrBottomSheet(qrData: initialQrData),
          ),
        ),
      ),
    );
  }
}
