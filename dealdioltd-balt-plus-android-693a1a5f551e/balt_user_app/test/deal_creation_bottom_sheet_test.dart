import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/widgets/deal_creation_bottom_sheet.dart';
import '../lib/deal_claim_bottom_sheet.dart';

void main() {
  testWidgets(
      'Dynamic Deal Details UI satisfies all Offer Type rules, calculations, validation, preview, and customer claim view',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Map<String, dynamic>? savedDeal;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DealCreationBottomSheet(
            initialDeal: null,
            shopName: 'Saffron Kitchen',
            shopPhotoUrl: '',
            onSaveDeal: (deal) {
              savedDeal = deal;
            },
            onCancel: () {},
          ),
        ),
      ),
    );

    // 1. Default is Flat off: Enter Chicken Tikka Masala, ₹20 original price and ₹17 offer price -> savings ₹3.00 and 15% OFF
    expect(find.text('Deal details · Flat off'), findsOneWidget);
    final textFields = find.byType(TextField);
    await tester.enterText(textFields.at(0), 'Chicken Tikka Masala');
    await tester.enterText(textFields.at(1), '20');
    await tester.enterText(textFields.at(2), '17');
    await tester.pump();

    expect(find.text('Savings: ₹3.00'), findsOneWidget);
    expect(find.text('15% OFF'), findsOneWidget);
    expect(find.text('LIMITED TIME · FLAT OFF'), findsOneWidget);
    expect(find.text('Flat off · Chicken Tikka Masala'), findsOneWidget);
    expect(find.text('Save ₹3.00 · 15% OFF'), findsOneWidget);

    // 2. Change the offer price -> savings and preview update immediately (e.g., ₹15 -> ₹5.00 savings, 25% OFF)
    await tester.enterText(textFields.at(2), '15');
    await tester.pump();
    expect(find.text('Savings: ₹5.00'), findsOneWidget);
    expect(find.text('25% OFF'), findsOneWidget);
    expect(find.text('Save ₹5.00 · 25% OFF'), findsOneWidget);

    // Restore ₹17 offer price
    await tester.enterText(textFields.at(2), '17');
    await tester.pump();

    // 3. Switch to Buy 1 Get 1 Free -> show quantity and qualifying item fields, not flat-discount Offer Price field
    await tester.tap(find.text('Buy 1 Get 1 Free'));
    await tester.pump();

    expect(find.text('Deal details · Buy 1 Get 1 Free'), findsOneWidget);
    expect(find.text('Offer Summary: Buy 1, Get 1 Free'), findsOneWidget);
    expect(find.text('BUY 1 GET 1 FREE'), findsOneWidget);
    expect(find.text('Buy 1 Chicken Tikka Masala, Get 1 Free'), findsOneWidget);
    expect(
      find.text(
        'Customer pays ₹20.00 for 1 item and receives 2 items (effective ₹10.00 per item).',
      ),
      findsOneWidget,
    );

    // 4. Switch to Percent Off -> calculate the final price correctly (e.g., ₹200 -> 15% off -> ₹170.00)
    await tester.tap(find.text('Percent off'));
    await tester.pump();

    expect(find.text('Deal details · Percent off'), findsOneWidget);
    final pctFields = find.byType(TextField);
    await tester.enterText(pctFields.at(1), '200');
    await tester.enterText(pctFields.at(2), '15');
    await tester.pump();

    expect(find.text('Offer Price: ₹170.00'), findsOneWidget);
    expect(find.text('Save ₹30.00'), findsOneWidget);
    expect(find.text('15% Off · Chicken Tikka Masala'), findsOneWidget);

    // 5. Select Free Item -> show purchase and free item details
    await tester.tap(find.text('Free Item'));
    await tester.pump();

    expect(find.text('Deal details · Free Item'), findsOneWidget);
    await tester.tap(find.text('+ Garlic Naan'));
    await tester.pump();
    expect(find.text('FREE: 1 × Garlic Naan'), findsOneWidget);

    // 6. Select Free Delivery -> hide irrelevant item-price fields
    await tester.tap(find.text('Free Delivery'));
    await tester.pump();

    expect(find.text('Deal details · Free Delivery'), findsOneWidget);
    expect(find.text('Original Price *', findRichText: true), findsNothing);
    expect(find.text('FREE DELIVERY'), findsOneWidget);
    expect(find.text('Minimum Order Value (optional)', findRichText: true), findsOneWidget);

    // 7. Select Happy Hour -> show schedule and discount fields
    await tester.tap(find.text('Happy Hour Promotion'));
    await tester.pump();

    expect(find.text('Deal details · Happy Hour Promotion'), findsOneWidget);
    expect(find.text('Happy Hour Start Time *', findRichText: true), findsOneWidget);
    expect(find.text('Happy Hour End Time *', findRichText: true), findsOneWidget);
    expect(find.textContaining('Active Schedule:'), findsOneWidget);

    // 8. Switch back to Flat off -> preserved Menu Item Name ('Chicken Tikka Masala') & Offer Price ('17')
    await tester.tap(find.text('Flat off'));
    await tester.pump();

    final flatFieldsBack = find.byType(TextField);
    await tester.enterText(flatFieldsBack.at(1), '20');
    await tester.pump();
    expect(find.text('Flat off · Chicken Tikka Masala'), findsOneWidget);
    expect(find.text('Savings: ₹3.00'), findsOneWidget);

    // 9. Validate invalid offer price (e.g., ₹25 >= ₹20 original price)
    await tester.enterText(flatFieldsBack.at(2), '25');
    await tester.pump();
    expect(
      find.text(
        'Offer price must be greater than ₹0 and less than the original price (₹20.00).',
      ),
      findsOneWidget,
    );

    // Restore valid ₹17 offer price
    await tester.enterText(flatFieldsBack.at(2), '17');
    await tester.pump();

    // 10. Scroll to the bottom of the form and submit successfully
    final saveButton = find.text('Save deal');
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pump();

    expect(savedDeal, isNotNull);
    expect(savedDeal!['offerType'], equals('Flat off'));
    expect(savedDeal!['offerPrice'], equals('₹17.00'));
    expect(savedDeal!['originalPrice'], equals('₹20.00'));
    expect(savedDeal!['savingsAmount'], equals('₹3.00'));

    // 11. Verify the saved offer displays correctly in the customer-facing DealClaimBottomSheet screen
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DealClaimBottomSheet(
            dealData: {
              'id': 101,
              'username': 'Saffron Kitchen',
              'dealTitle': savedDeal!['title'],
              'dealDescription': savedDeal!['description'],
              'offerPrice': savedDeal!['offerPrice'],
              'originalPrice': savedDeal!['originalPrice'],
              'discount': savedDeal!['discount'],
              'offerBadge': savedDeal!['offerBadge'],
              'availableThrough': savedDeal!['availableThrough'],
              'dealSwipeLimit': savedDeal!['dealSwipeLimit'],
            },
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Flat off · Chicken Tikka Masala'), findsOneWidget);
    expect(find.textContaining('₹17.00'), findsWidgets);
    expect(find.text('₹20.00'), findsOneWidget);
  });
}
