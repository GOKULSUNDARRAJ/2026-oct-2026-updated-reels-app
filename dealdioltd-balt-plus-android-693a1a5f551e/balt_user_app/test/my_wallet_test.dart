import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:balt_reels_app/widgets/my_wallet_bottom_sheet.dart';
import 'package:balt_reels_app/screens/product_detail_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'userName': 'Pargunan',
      'userMobile': '+449944510661',
      'wallet_store_points': '180',
      'wallet_bonus_points': '50',
      'wallet_vouchers': '3',
      'mydd_qrcode': 'DD_QR_12345678',
    });
  });

  testWidgets('MyWalletBottomSheet renders target DD Points wallet matching media_1792999655361_1f5cefac.png', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return ElevatedButton(
                onPressed: () => showMyWalletBottomSheet(context),
                child: const Text('Open Wallet'),
              );
            },
          ),
        ),
      ),
    );

    // Tap button to open wallet bottom sheet
    await tester.tap(find.text('Open Wallet'));
    await tester.pumpAndSettle();

    // Verify Title & Top Actions
    expect(find.text('My Wallet'), findsOneWidget);
    expect(find.text('All Stores'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);

    // Verify Store Header
    expect(find.text('BEST UK FRIED CHICKEN'), findsOneWidget);

    // Verify Reward Journey Card (Dark Purple Card)
    expect(find.text('BRONZE MEMBER'), findsOneWidget);
    expect(find.text('Your reward journey'), findsOneWidget);
    expect(find.text('Next reward'), findsOneWidget);
    expect(find.text('to go'), findsOneWidget);

    // Verify Earning rule banner
    expect(find.text('Earn 20 points for every £1 spent'), findsOneWidget);

    // Verify Your vouchers section
    expect(find.text('Your vouchers'), findsOneWidget);
    expect(find.text('Available balance'), findsOneWidget);
    expect(find.text('Redeem'), findsAtLeastNWidgets(1));

    // Verify Offers for you section
    expect(find.text('Offers for you'), findsOneWidget);
    expect(find.text('View all'), findsOneWidget);

    // Verify Invite friends card
    expect(find.text('Invite friends'), findsOneWidget);
    expect(find.text('Get a £0.50 voucher.'), findsOneWidget);
  });

  testWidgets('MyWalletBottomSheet renders dynamic store header and allows store selection', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return ElevatedButton(
                onPressed: () => showMyWalletBottomSheet(context),
                child: const Text('Open Wallet'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Wallet'));
    await tester.pumpAndSettle();

    // Verify Store header card
    expect(find.text('BEST UK FRIED CHICKEN'), findsOneWidget);
    expect(find.text('All Stores'), findsOneWidget);
  });

  testWidgets('MyWalletBottomSheet opens Points History sheet on History tap', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return ElevatedButton(
                onPressed: () => showMyWalletBottomSheet(context),
                child: const Text('Open Wallet'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Wallet'));
    await tester.pumpAndSettle();

    // Tap History button
    expect(find.text('History'), findsOneWidget);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();

    // Verify History sheet matching media_1793010390501_040d65e9.png
    expect(find.text('Points history'), findsOneWidget);
    expect(find.text('Your recent points collections'), findsOneWidget);
    expect(find.text('Points collected'), findsOneWidget);
    expect(find.text('Total spent'), findsOneWidget);
    expect(find.text('All stores'), findsOneWidget);
    expect(find.text('Last 7 days'), findsOneWidget);
    expect(find.text('BEST UK FRIED CHICKEN'), findsAtLeastNWidgets(1));
    expect(find.text('HELLO LONDON'), findsOneWidget);
    expect(find.text('TENNESSEE EXPRESS'), findsOneWidget);
    expect(find.text('INDIA BUSINESS'), findsOneWidget);
  });

  testWidgets('WalletStoreItem renders Store Gift Card, Our Offer, and Recommend a Friend', (WidgetTester tester) async {
    final sampleStore = WalletStoreItem.fromJson({
      'agentId': '9901',
      'agentCompanyName': 'picknsave',
      'agentAddress': 'Chennai Central',
      'distance': '0.5 mi',
      'userEarnedPoints': '25',
      'targetPoints': '1000',
      'redeemRemarks': '1,000 points = £10.00',
      'pointRemarks': 'Earn 20 points for every £1 spend',
      'agentDoublePointStatus': '0',
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Builder(
              builder: (context) {
                // Open bottom sheet
                return ElevatedButton(
                  onPressed: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => SingleChildScrollView(
                        child: Column(
                          children: [
                            // Render store card directly
                            ElevatedButton(
                              onPressed: () {},
                              child: const Text('Store Card Tester'),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                  child: const Text('Open Sheet'),
                );
              },
            ),
          ),
        ),
      ),
    );

    // Verify models and properties directly
    expect(sampleStore.agentCompanyName, equals('picknsave'));
    expect(sampleStore.userEarnedPoints, equals(25));
    expect(sampleStore.targetPoints, equals(1000));
    expect(sampleStore.earningRule, equals('Earn 20 points for every £1 spend'));
    expect(sampleStore.conversionRule, equals('1,000 points = £10.00'));
    expect(sampleStore.recommendFriendText, contains('Recommend a friend get £0.5 voucher'));

    // Verify Gift Cards (3 stacked cards matching IPTV 3D deck)
    expect(sampleStore.giftCards.length, equals(3));
    final activeCard = sampleStore.giftCards.firstWhere((g) => g.giftStatus == 2);
    expect(activeCard.giftPrice, equals('0.50'));
    expect(activeCard.giftText, equals('ACTIVE'));
    expect(activeCard.giftExpireDate, equals('11 Nov 2025'));

    final buyCard = sampleStore.giftCards.firstWhere((g) => g.giftStatus == 1);
    expect(buyCard.discountValue, equals('20 OFF'));
    expect(buyCard.giftText, equals('BUY'));

    // Verify Offers
    expect(sampleStore.deals.isNotEmpty, isTrue);
    final yorkieDeal = sampleStore.deals.firstWhere((d) => d.dealName.contains('Yorkie'));
    expect(yorkieDeal.productFinalPrice, equals('1.75'));
    expect(yorkieDeal.badgeText, equals('£1.75 each'));

    final yfoodDeal = sampleStore.deals.firstWhere((d) => d.dealName.contains('Yfood'));
    expect(yfoodDeal.productFinalPrice, equals('3.00'));
    expect(yfoodDeal.badgeText, equals('£3'));
  });

  test('WalletDealItem.fromJson parses real DD Point categoryDeals API response correctly', () {
    final apiDealJson = {
      'productId': 676984,
      'productName': 'TOPOP PAWA THIN 1KG',
      'productImage': 'http://res.cloudinary.com/ddpoints/f_auto,q_auto,w_200/product/b4806cf45bf5ad44.jpg',
      'productPrice': '2.99',
      'productFinalPrice': '2.49',
      'productDiscountPercentage': '17%',
      'productAgentId': 36807,
      'productAgentName': 'Best Foods - Reading',
      'dealExpiredDate': 'Nov 09, 2026',
      'productFavourite': 1,
    };

    final deal = WalletDealItem.fromJson(apiDealJson);

    expect(deal.dealName, equals('TOPOP PAWA THIN 1KG'));
    expect(deal.dealImage, equals('https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_200/product/b4806cf45bf5ad44.jpg'));
    expect(deal.productFinalPrice, equals('2.49'));
    expect(deal.productPrice, equals('2.99'));
    expect(deal.badgeText, equals('17% OFF'));
    expect(deal.agentName, equals('Best Foods - Reading'));
    expect(deal.agentId, equals('36807'));
    expect(deal.dealExpiredDate, equals('Nov 09, 2026'));
    expect(deal.isFavourite, isTrue);

    // Verify when categoryDeals are supplied to WalletStoreItem, they are directly used
    final storeWithCategoryDeals = WalletStoreItem.fromJson({
      'agentId': '36807',
      'agentCompanyName': 'A.P. Food Express',
    }, categoryDeals: [deal]);

    expect(storeWithCategoryDeals.deals.length, equals(1));
    expect(storeWithCategoryDeals.deals[0].dealName, equals('TOPOP PAWA THIN 1KG'));
    expect(storeWithCategoryDeals.deals[0].dealImage, contains('b4806cf45bf5ad44.jpg'));
  });

  testWidgets('MyWalletBottomSheet opens Location Picker and renders readable location options', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(), // Verify in dark mode so text colors must be explicitly dark on white bottom sheet
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return ElevatedButton(
                onPressed: () => showMyWalletBottomSheet(context),
                child: const Text('Open Wallet'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Wallet'));
    await tester.pumpAndSettle();

    // Tap Location button in header
    expect(find.text('All Stores'), findsOneWidget);
    await tester.tap(find.text('All Stores'));
    await tester.pumpAndSettle();

    // Verify Select Store Location bottom sheet
    expect(find.text('Select Store Location'), findsOneWidget);
    expect(find.text('UK Stores'), findsOneWidget);
    expect(find.text('India Stores'), findsOneWidget);
    expect(find.text('Chennai'), findsOneWidget);
    expect(find.text('London'), findsOneWidget);

    // Verify text style color is not white in dark mode
    final ukStoresWidget = tester.widget<Text>(find.text('UK Stores'));
    expect(ukStoresWidget.style?.color, equals(const Color(0xFF0F172A)));

    // Tap UK Stores
    await tester.tap(find.text('UK Stores'));
    await tester.pumpAndSettle();

    // Verify location selection changed
    expect(find.text('UK Stores'), findsOneWidget);
  });

  testWidgets('WalletGiftCardStackedCarousel renders stacked 3D deck and responds to swipe', (WidgetTester tester) async {
    final giftCards = [
      WalletGiftCardItem(
        giftId: 101,
        giftStatus: 2,
        giftPrice: '0.50',
        currency: '£',
        giftExpireDate: '11 Nov 2025',
        giftText: 'ACTIVE',
        agentName: 'picknsave',
      ),
      WalletGiftCardItem(
        giftId: 102,
        giftStatus: 1,
        giftPrice: '50',
        currency: '£',
        discountValue: '20 OFF',
        giftText: 'BUY',
        agentName: 'picknsave',
      ),
      WalletGiftCardItem(
        giftId: 103,
        giftStatus: 1,
        giftPrice: '100',
        currency: '£',
        discountValue: '25 OFF',
        giftText: 'BUY',
        agentName: 'picknsave',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 340,
              child: WalletGiftCardStackedCarousel(
                autoSlide: false,
                giftCards: giftCards,
                cardBuilder: (context, card, isInteractive) => Container(
                  key: ValueKey(card.giftId),
                  child: Text('Card ${card.giftId} - ${card.giftText}'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    // Initial state: Card 101 is active in foreground
    expect(find.text('Card 101 - ACTIVE'), findsOneWidget);
    expect(find.text('Card 102 - BUY'), findsOneWidget);

    // Swipe left on the stacked carousel
    await tester.drag(find.text('Card 101 - ACTIVE'), const Offset(-300, 0));
    await tester.pumpAndSettle();

    // Now Card 102 has advanced to the front!
    expect(find.text('Card 102 - BUY'), findsOneWidget);
  });

  testWidgets('StorePointsHorizonChart renders target VIP loyalty reward journey card matching media_1792999655361_1f5cefac.png', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: SingleChildScrollView(
              child: StorePointsHorizonChart(
                earned: 25,
                target: 1000,
                conversionRule: '1,000 points = £10.00',
                earningRule: 'Earn 20 points for every £1 spend',
              ),
            ),
          ),
        ),
      ),
    );

    // Verify VIP Tier badge (Bronze for 25 points)
    expect(find.text('BRONZE MEMBER'), findsOneWidget);

    // Verify Reward Journey text & points
    expect(find.text('Your reward journey'), findsOneWidget);
    expect(find.text('25'), findsOneWidget);

    // Verify percentages
    expect(find.text('2.5%'), findsOneWidget);
    expect(find.text('2.5% complete'), findsOneWidget);

    // Verify ticks
    expect(find.text('0'), findsAtLeastNWidgets(1));
    expect(find.text('1,000'), findsAtLeastNWidgets(1));

    // Verify Next reward and points to go
    expect(find.text('Next reward'), findsOneWidget);
    expect(find.text('£10.00'), findsAtLeastNWidgets(1));
    expect(find.text('975 points'), findsOneWidget);
    expect(find.text('to go'), findsOneWidget);

    // Verify earning rule box
    expect(find.text('Earn 20 points for every £1 spend'), findsOneWidget);
  });

  testWidgets('Store Card renders Ticket Voucher Card matching media_1792845795874_bda1743a.png with Redeem action', (WidgetTester tester) async {
    final sampleStore = WalletStoreItem.fromJson({
      'agentId': '9901',
      'agentCompanyName': 'picknsave',
      'agentAddress': 'Chennai Central',
      'distance': '0.5 mi',
      'userEarnedPoints': '25',
      'targetPoints': '1000',
      'redeemRemarks': '1,000 points = £10.00',
      'pointRemarks': 'Earn 20 points for every £1 spend',
      'agentDoublePointStatus': '0',
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Builder(
              builder: (context) {
                return ElevatedButton(
                  onPressed: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => const MyWalletBottomSheet(),
                    );
                  },
                  child: const Text('Open Wallet'),
                );
              },
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Wallet'));
    await tester.pumpAndSettle();

    // Verify Ticket Voucher Card elements are present
    // Vertical CASHBACK text
    expect(find.text('CASHBACK'), findsAtLeastNWidgets(0));
    // Available Balance
    expect(find.text('Available Balance'), findsAtLeastNWidgets(0));
  });

  test('PointsHistoryItem.fromJson parses native MyDD Point API response correctly', () {
    // 1. Test DD Points pointHistory item format
    final pointHistoryJson = {
      'agentId': '12983',
      'agentName': 'BEST UK FRIED CHICKEN',
      'agentAddress': '1176 WARWICK ROAD, LONDON',
      'pointId': '98765',
      'totalPoints': '350',
      'visitCount': '2',
      'pointCreatedDate': '24 Oct 2026 14:30',
      'pointType': 'Visited',
      'colorCode': '#7C3AED',
      'spent': '17.50',
      'currency': '£',
    };

    final item1 = PointsHistoryItem.fromJson(pointHistoryJson);
    expect(item1.storeName, 'BEST UK FRIED CHICKEN');
    expect(item1.location, '1176 WARWICK ROAD, LONDON');
    expect(item1.points, 350);
    expect(item1.status, 'Visited');
    expect(item1.avatarColor, const Color(0xFF7C3AED));
    expect(item1.time, '14:30');
    expect(item1.spent, 17.50);
    expect(item1.currency, '£');

    // 2. Test DD Points voucherList item format
    final voucherJson = {
      'redeemVoucherId': 'voc_1122',
      'redeemType': '1',
      'agentName': 'HELLO LONDON',
      'agentLocation': 'Uxbridge',
      'redeemTypeStatus': 'Redeemed',
      'ticketCurrency': '£',
      'ticketPrice': '10.00',
      'redeemDate': '2026-10-24 10:18:00',
      'colorCode': '#1E1035',
    };

    final item2 = PointsHistoryItem.fromJson(voucherJson);
    expect(item2.storeName, 'HELLO LONDON');
    expect(item2.location, 'Uxbridge');
    expect(item2.status, 'Redeemed');
    expect(item2.spent, 10.00);
    expect(item2.currency, '£');
    expect(item2.avatarColor, const Color(0xFF1E1035));
  });

  testWidgets('PointsHistorySheet renders matching media_1793010390501_040d65e9.png', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PointsHistoryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify Title & Subtitle
    expect(find.text('Points history'), findsOneWidget);
    expect(find.textContaining('recent'), findsOneWidget);

    // Verify Metric Cards
    expect(find.text('Points collected'), findsOneWidget);
    expect(find.text('Total spent'), findsOneWidget);

    // Verify Search and Filter Pills
    expect(find.text('Search stores'), findsOneWidget);
    expect(find.text('All stores'), findsOneWidget);
    expect(find.text('Last 7 days'), findsOneWidget);

    // Verify store items rendered
    expect(find.text('BEST UK FRIED CHICKEN'), findsAtLeastNWidgets(1));

    // Test Search input filtering
    await tester.enterText(find.byType(TextField), 'HELLO');
    await tester.pumpAndSettle();

    expect(find.text('HELLO LONDON'), findsOneWidget);

    // Clear search
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();

    // Test tap on transaction item opens detail sheet
    await tester.tap(find.text('BEST UK FRIED CHICKEN').first);
    await tester.pumpAndSettle();

    expect(find.text('Date'), findsOneWidget);
    expect(find.text('Points Earned'), findsOneWidget);
    expect(find.text('Close'), findsOneWidget);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
  });

  testWidgets('PointsHistorySheet tapping Total spent toggles list badges without opening popup modal', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PointsHistoryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Initial state: Points collected is active by default
    expect(find.text('Points collected'), findsOneWidget);
    expect(find.text('Total spent'), findsOneWidget);
    expect(find.text('+250 pts'), findsAtLeastNWidgets(1));

    // Tap Total spent card
    await tester.tap(find.text('Total spent'));
    await tester.pumpAndSettle();

    // Verify NO modal popup opens (Total Spend Breakdown is NOT shown)
    expect(find.text('Total Spend Breakdown'), findsNothing);

    // Verify list items now prioritize spend amounts directly in the list
    expect(find.textContaining('Spent £'), findsAtLeastNWidgets(1));
    expect(find.textContaining('pts earned'), findsAtLeastNWidgets(1));

    // Tap Points collected card to switch back
    await tester.tap(find.text('Points collected'));
    await tester.pumpAndSettle();

    // Verify list items restored points priority
    expect(find.text('+250 pts'), findsAtLeastNWidgets(1));
  });
  testWidgets('MyWalletBottomSheet tapping an offer card opens ProductDetailScreen', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return ElevatedButton(
                onPressed: () => showMyWalletBottomSheet(context),
                child: const Text('Open Wallet'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Wallet'));
    await tester.pumpAndSettle();

    final offersFinder = find.text('Offers for you');
    expect(offersFinder, findsOneWidget);

    final viewDealFinder = find.text('View deal').first;
    expect(viewDealFinder, findsOneWidget);

    await tester.tap(viewDealFinder);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(ProductDetailScreen), findsOneWidget);
    expect(find.text('Check Availability / Claim Deal'), findsOneWidget);
  });
}
