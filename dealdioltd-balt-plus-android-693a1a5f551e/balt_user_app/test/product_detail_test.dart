import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:balt_reels_app/screens/product_detail_screen.dart';

void main() {
  testWidgets('ProductDetailScreen renders product info matching media_1793097188762_786b0d5a.png', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final mockDeal = {
      'dealId': 'makkal_deal_munchee',
      'productId': '677050',
      'dealName': 'MUNCHEE SUPER CREAM CRACKER 190G',
      'dealImage': 'https://m.media-amazon.com/images/I/71RNJ4NIXGL.jpg',
      'dealDescription': 'Munchee Super Cream Cracker 190g',
      'productPrice': '200',
      'productDiscountPercentage': '30',
      'productFinalPrice': '140',
      'productCurrency': 'Rs',
      'dealExpiredDate': '277 days left',
      'dealAvailability': '27.10.2026 - 31.07.2027',
      'agentName': 'SPAR Supermarket - Thalawathugoda',
      'agentDistance': '685.14km',
    };

    final mockRelated = [
      {
        'dealId': 'makkal_deal_1',
        'dealName': 'STEUARTS ORIGINAL BOPF TEA 400G',
        'dealImage': 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_800/agent/banner/1669644441922.jpg',
        'dealDescription': 'Steuarts Tea description',
        'productPrice': '650',
        'productDiscountPercentage': '29',
        'productFinalPrice': '460',
        'productCurrency': 'Rs',
        'dealExpiredDate': '277 days left',
        'dealAvailability': '27.10.2026 - 31.07.2027',
        'agentName': 'SPAR Supermarket - Thalawathugoda',
        'agentDistance': '685.14km',
      },
      {
        'dealId': 'makkal_deal_2',
        'dealName': 'MAGGI COCONUT MILK POWDER 300G',
        'dealImage': 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_800/agent/banner/1669644546349.jpg',
        'productPrice': '750',
        'productDiscountPercentage': '15',
        'productFinalPrice': '640',
        'productCurrency': 'Rs',
        'dealExpiredDate': '277 days left',
      },
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: ProductDetailScreen(
          deal: mockDeal,
          allDeals: mockRelated,
          shopName: 'SPAR Supermarket - Thalawathugoda',
        ),
      ),
    );

    await tester.pump();

    // Verify Title
    expect(find.text('MUNCHEE SUPER CREAM CRACKER 190G'), findsOneWidget);

    // Verify 30% OFF badge
    expect(find.text('30% OFF'), findsOneWidget);

    // Verify Days left
    expect(find.text('277 days left'), findsOneWidget);

    // Verify Prices
    expect(find.text('Rs140'), findsOneWidget);
    expect(find.text('Rs200'), findsOneWidget);

    // Verify Availability row
    expect(find.text('Availability :  '), findsOneWidget);
    expect(find.text('27.10.2026 - 31.07.2027'), findsOneWidget);

    // Verify Store & Distance
    expect(find.text('SPAR Supermarket - Thalawathugoda'), findsOneWidget);
    expect(find.text('685.14km'), findsOneWidget);

    // Verify Description
    expect(find.text('Description'), findsOneWidget);
    expect(find.text('Munchee Super Cream Cracker 190g'), findsOneWidget);

    // Verify Related Products
    expect(find.text('Related Products'), findsOneWidget);
    expect(find.text('STEUARTS ORIGINAL BOPF TEA 400G'), findsOneWidget);
    expect(find.text('MAGGI COCONUT MILK POWDER 300G'), findsOneWidget);

    // Verify bottom action button
    expect(find.text('Check Availability / Claim Deal'), findsOneWidget);

    // Tap on a related product (Steuarts Tea) to test in-page update
    await tester.tap(find.text('STEUARTS ORIGINAL BOPF TEA 400G'));
    await tester.pump(const Duration(milliseconds: 300));

    // Page updates in-place:
    expect(find.text('STEUARTS ORIGINAL BOPF TEA 400G'), findsOneWidget);
    expect(find.text('29% OFF'), findsOneWidget);
    expect(find.text('Rs460'), findsOneWidget);
    expect(find.text('Steuarts Tea description'), findsOneWidget);

    // Previous product is now in related products:
    expect(find.text('MUNCHEE SUPER CREAM CRACKER 190G'), findsOneWidget);
  });
}
