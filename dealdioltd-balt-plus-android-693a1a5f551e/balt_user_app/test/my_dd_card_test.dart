import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:balt_reels_app/widgets/my_dd_qr_bottom_sheet.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'mydd_qrcode': 'DD_QR_12345678',
      'mydd_user_uuid': 'UUID_ABC_XYZ_999',
      'userMobile': '+449944510661',
      'userName': 'Pargunan',
    });
  });

  testWidgets('MyDdQrBottomSheet renders Your QR Code, QR image, and Collect Points', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return ElevatedButton(
                onPressed: () => showMyDdQrBottomSheet(context),
                child: const Text('Open QR Sheet'),
              );
            },
          ),
        ),
      ),
    );

    // Tap button to open bottom sheet
    await tester.tap(find.text('Open QR Sheet'));
    await tester.pumpAndSettle();

    // Verify Title: "Your QR Code"
    expect(find.text('Your QR Code'), findsOneWidget);

    // Verify QR Code image
    expect(find.byType(QrImageView), findsOneWidget);

    // Verify Subtitle: "* Collect Points"
    expect(find.text('* Collect Points'), findsOneWidget);

    // Verify Close button
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);

    // Tap close button and verify dismissed
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Your QR Code'), findsNothing);
  });
}
