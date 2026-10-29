import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:balt_reels_app/publish_reel_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'Add Deal modal renders 3-step UI (Offer type, Deal details, Deal Swipe Count) without backend menu or templates and auto-calculates Offer price',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const MaterialApp(
          home: PublishReelScreen(
            mediaPath: '',
            isVideo: false,
            isPostMode: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open the Add Deal modal by toggling the Add deal switch
      final dealSwitchFinder = find.byType(Switch).first;
      await tester.ensureVisible(dealSwitchFinder);
      await tester.tap(dealSwitchFinder);
      await tester.pumpAndSettle();

      // Verify old template/backend menu UI is NOT present
      expect(find.text('Choose a deal template'), findsNothing);
      expect(find.text('Make it yours'), findsNothing);
      expect(find.textContaining('Menu Items Available'), findsNothing);

      // Verify Step 1: Offer type & all 10 offer type chips
      expect(find.text('1'), findsWidgets);
      expect(find.text('Offer type'), findsOneWidget);
      expect(find.text('Flat off'), findsOneWidget);
      expect(find.text('Free Item'), findsOneWidget);
      expect(find.text('Buy 1 Get 1 Free'), findsOneWidget);
      expect(find.text('Percent off'), findsOneWidget);
      expect(find.text('Menu Item Discount'), findsOneWidget);
      expect(find.text('Free Delivery'), findsOneWidget);
      expect(find.text('Percent off with Periodic Budget'), findsOneWidget);
      expect(find.text('Happy Hour Promotion'), findsOneWidget);
      expect(find.text('Flat off (Uber One)'), findsOneWidget);
      expect(find.text('BOGO (Custom Schedule)'), findsOneWidget);

      // Verify Live customer preview card is present
      expect(find.text('Live customer preview'), findsOneWidget);
      expect(find.byKey(const ValueKey('live_customer_preview_card')), findsOneWidget);
      expect(find.text('LIMITED TIME · FLAT OFF'), findsOneWidget);

      // Verify switching Offer type dynamically changes Step 2 fields and Live preview
      await tester.tap(find.text('Happy Hour Promotion'));
      await tester.pumpAndSettle();
      expect(find.text('LIMITED TIME · HAPPY HOUR PROMOTION'), findsOneWidget);
      expect(
        find.text('Enter Happy Hour item (e.g., Starters & Mocktails)'),
        findsOneWidget,
      );
      expect(
        find.text('e.g., Mon–Fri, 4:00 PM – 7:00 PM'),
        findsOneWidget,
      );

      // Switch to Buy 1 Get 1 Free and verify BOGO fields appear
      await tester.tap(find.text('Buy 1 Get 1 Free'));
      await tester.pumpAndSettle();
      expect(find.text('LIMITED TIME · BUY 1 GET 1 FREE'), findsOneWidget);
      expect(
        find.text('Enter Buy 1 menu item (e.g., Classic Smash Burger)'),
        findsOneWidget,
      );
      expect(
        find.text('Enter Get 1 Free item (e.g., Second Smash Burger)'),
        findsOneWidget,
      );

      // Switch back to Flat off
      await tester.tap(find.text('Flat off'));
      await tester.pumpAndSettle();

      // Verify Step 2: Deal details
      expect(find.text('2'), findsOneWidget);
      expect(find.text('Deal details'), findsOneWidget);
      expect(
        find.text('Enter menu item name (e.g., Chicken Tikka Masala)'),
        findsOneWidget,
      );
      expect(find.text('Offer price (Auto calculated)'), findsOneWidget);
      expect(find.text('£0.00'), findsOneWidget);

      // Verify Available through 4 cards
      await tester.ensureVisible(find.text('In restaurant only'));
      expect(find.text('In restaurant only'), findsOneWidget);
      expect(find.text('App'), findsOneWidget);
      expect(find.text('Delivery'), findsOneWidget);
      expect(find.text('Collection'), findsOneWidget);

      // Verify Expiry Date & Expiry Time placeholders
      await tester.ensureVisible(find.text('DD/MM/YYYY'));
      expect(find.text('DD/MM/YYYY'), findsOneWidget);
      expect(find.text('HH:MM'), findsOneWidget);

      // Verify Step 3: Deal Swipe Count
      await tester.ensureVisible(find.text('Deal Swipe Count'));
      expect(find.text('3'), findsOneWidget);
      expect(find.text('Deal Swipe Count'), findsOneWidget);
      expect(
        find.text('How many times can each user swipe to claim this deal?'),
        findsOneWidget,
      );
      expect(find.text('1 Time'), findsWidgets);
      expect(find.text('2 Times'), findsWidgets);
      expect(find.text('3 Times'), findsWidgets);
      expect(find.text('5 Times'), findsWidgets);
      expect(find.text('10 Times'), findsWidgets);
      expect(find.text('Custom swipe count:'), findsOneWidget);

      // Enter menu item name, Original price (17.99), and Discount amount (4.00)
      final menuField = find.widgetWithText(
        TextField,
        'Enter menu item name (e.g., Chicken Tikka Masala)',
      );
      await tester.ensureVisible(menuField);
      await tester.enterText(menuField, 'Chicken Tikka Masala');
      await tester.pumpAndSettle();

      final numericFields = find.widgetWithText(TextField, '0.00');
      expect(numericFields, findsNWidgets(2));
      await tester.ensureVisible(numericFields.at(0));
      await tester.enterText(numericFields.at(0), '17.99');
      await tester.pumpAndSettle();
      await tester.enterText(numericFields.at(1), '4.00');
      await tester.pumpAndSettle();

      // Auto-calculated Offer price should be £13.99 (17.99 - 4.00)
      expect(find.text('£13.99'), findsOneWidget);

      // Select 'Delivery' channel and '3 Times' swipe count in modal
      await tester.ensureVisible(find.text('Delivery').last);
      await tester.tap(find.text('Delivery').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('3 Times').last);
      await tester.tap(find.text('3 Times').last);
      await tester.pumpAndSettle();

      // Save deal
      final saveBtn = find.text('Save deal');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // Verify deal was saved to PublishReelScreen
      expect(find.text('Deal: £4.00 Off Chicken Tikka Masala'), findsOneWidget);
      expect(find.text('Offer: £13.99'), findsOneWidget);
      expect(find.text('Can Swipe: 3x'), findsOneWidget);
    },
  );
}
