import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:balt_reels_app/screens/product_detail_screen.dart';

void main() {
  testWidgets('ProductDetailScreen renders Deal details UI matching specification', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));

    final sampleDeal = {
      'dealId': 'deal_malli_urid',
      'dealName': 'MALLI URID GOTA 2KG',
      'dealImage': '',
      'productPrice': '4.99',
      'productFinalPrice': '4.49',
      'productDiscountPercentage': '10',
      'productCurrency': '£',
      'badgeText': '10% OFF',
      'dealExpiredDate': 'Nov 30, 2026',
      'agentName': 'BEST UK FRIED CHICKEN',
      'agentAddress': 'Participating store',
      'agentDistance': '0.02 mi',
    };

    await tester.pumpWidget(
      MaterialApp(
        home: ProductDetailScreen(
          deal: sampleDeal,
          shopName: 'BEST UK FRIED CHICKEN',
          shopAddress: 'Participating store',
        ),
      ),
    );
    await tester.pump();

    // Header
    expect(find.text('Deal details'), findsOneWidget);
    expect(find.byIcon(Icons.share_outlined), findsOneWidget);
    expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);

    // Hero badge, title, subtitle, pricing, savings & validity
    expect(find.text('10% OFF'), findsOneWidget);
    expect(find.text('MALLI URID GOTA 2KG'), findsOneWidget);
    expect(find.text('Grocery offer'), findsOneWidget);
    expect(find.text('£4.49'), findsOneWidget);
    expect(find.text('£4.99'), findsOneWidget);
    expect(find.text('Save £0.50'), findsOneWidget);
    expect(find.text('Valid until 30 Nov 2026'), findsOneWidget);

    // Card 1: About this deal
    expect(find.text('About this deal'), findsOneWidget);
    expect(
      find.text('Enjoy £0.50 off Malli Urid Gota 2kg at the participating store.'),
      findsOneWidget,
    );

    // Card 2: Available in store
    expect(find.text('Available in store'), findsOneWidget);
    expect(find.text('Visit the store to enjoy this offer.'), findsOneWidget);

    // Card 3: Available at
    expect(find.text('Available at'), findsOneWidget);
    expect(find.text('B'), findsOneWidget);
    expect(find.text('BEST UK FRIED CHICKEN'), findsOneWidget);
    expect(find.text('Uxbridge · 0.02 mi'), findsOneWidget);
    expect(find.text('Get directions'), findsOneWidget);

    // Card 4: Offer terms
    expect(find.text('Offer terms'), findsOneWidget);
    expect(find.text('1. Valid on the featured 2kg pack only.'), findsOneWidget);
    expect(find.text('2. Subject to availability.'), findsOneWidget);
    expect(find.text('3. Offer ends 30 November 2026.'), findsOneWidget);
    expect(find.text('Illustrative offer details.'), findsOneWidget);

    // Bottom bar
    expect(find.text('Save deal'), findsOneWidget);
    expect(find.text('Find saved offers in your deals.'), findsOneWidget);

    // Test heart toggle
    await tester.tap(find.byIcon(Icons.favorite_border_rounded));
    await tester.pump();
    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);

    await tester.binding.setSurfaceSize(null);
  });
}
