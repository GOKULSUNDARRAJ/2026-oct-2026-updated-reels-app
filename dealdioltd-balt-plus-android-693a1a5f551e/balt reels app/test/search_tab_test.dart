import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:balt_reels_app/screens/tabs/search_tab.dart';
import 'package:balt_reels_app/screens/profile_reels_player_screen.dart';

void main() {
  final sampleReels = [
    {
      'id': 'reel_1',
      'videoUrl': 'https://example.com/reel1.mp4',
      'thumbnailUrl': 'https://example.com/thumb1.jpg',
      'username': 'kfc',
      'caption': 'My new Post #balt',
      'views': '1400000',
    },
    {
      'id': 'reel_2',
      'videoUrl': 'https://example.com/reel2.mp4',
      'thumbnailUrl': 'https://example.com/thumb2.jpg',
      'username': 'Makkal Kadai',
      'caption': 'My new Reel #balt',
      'views': '910000',
    },
  ];

  testWidgets('SearchTab renders Instagram-style Reels explore grid matching media_1793101877399_c4aeef00.png', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SearchTab(
            homeFeedData: sampleReels,
            reelsData: const [],
            registeredRestaurants: const [],
            onNavigateToReel: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();

    // Verify "Reels & Videos" header is removed when only reels are shown
    expect(find.textContaining('Reels & Videos'), findsNothing);

    // Verify Instagram-style eye icons are rendered
    expect(find.byIcon(Icons.remove_red_eye_outlined), findsAtLeastNWidgets(2));

    // Verify formatted view count text (1.4M and 910K)
    expect(find.text('1.4M'), findsOneWidget);
    expect(find.text('910K'), findsOneWidget);

    // Verify @username and caption are NOT rendered on the grid tiles (matching Image 1)
    expect(find.text('@kfc'), findsNothing);
    expect(find.text('My new Post #balt'), findsNothing);

    // Verify GridView configuration: 3 columns and tall 0.58 aspect ratio
    final gridFinder = find.byType(GridView);
    expect(gridFinder, findsOneWidget);
    final GridView gridView = tester.widget(gridFinder);
    final delegate = gridView.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 3);
    expect(delegate.childAspectRatio, 0.58);
  });

  testWidgets('Tapping a reel in SearchTab navigates to Reels page and clicking Back returns to SearchTab', (WidgetTester tester) async {
    int activeNavIndex = 2; // Start on Search page
    final List<int> tabHistory = [0, 2];
    Map<String, dynamic>? selectedReel;

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            void navigateToReelInTab(Map<String, dynamic> post) {
              setState(() {
                if (tabHistory.isEmpty) {
                  tabHistory.add(activeNavIndex);
                } else if (tabHistory.last != activeNavIndex) {
                  tabHistory.add(activeNavIndex);
                }
                if (tabHistory.last != 1) {
                  tabHistory.add(1);
                }
                activeNavIndex = 1;
                selectedReel = post;
              });
            }

            void handleBackPress() {
              if (activeNavIndex == 0) return;
              setState(() {
                while (tabHistory.isNotEmpty && tabHistory.last == activeNavIndex) {
                  tabHistory.removeLast();
                }
                if (tabHistory.isNotEmpty) {
                  activeNavIndex = tabHistory.last;
                } else {
                  activeNavIndex = 0;
                  tabHistory.clear();
                  tabHistory.add(0);
                }
              });
            }

            return Scaffold(
              body: IndexedStack(
                index: activeNavIndex,
                children: [
                  const Center(child: Text('Home Tab')),
                  Column(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back),
                        onPressed: handleBackPress,
                      ),
                      Text('Reels Tab: ${selectedReel?['username'] ?? ''}'),
                    ],
                  ),
                  SearchTab(
                    homeFeedData: sampleReels,
                    reelsData: const [],
                    registeredRestaurants: const [],
                    onNavigateToReel: navigateToReelInTab,
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
    await tester.pump();

    // Initially on Search page (index 2)
    expect(activeNavIndex, 2);

    // Tap a reel tile in Search page
    await tester.tap(find.text('1.4M'));
    await tester.pump();

    // Should navigate to Reels page (index 1) with tabHistory [0, 2, 1]
    expect(activeNavIndex, 1);
    expect(tabHistory, [0, 2, 1]);
    expect(selectedReel?['id'], 'reel_1');

    // Click back button in Reels page
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pump();

    // Should return to Search page (index 2), NOT Home page (index 0)
    expect(activeNavIndex, 2);
    expect(tabHistory, [0, 2]);
  });

  testWidgets('ProfileReelsPlayerScreen opened from Shop Profile does not show bottom tab bar and returns to Shop Profile on Back', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ProfileReelsPlayerScreen(
                        reels: [],
                        initialIndex: 0,
                      ),
                    ),
                  );
                },
                child: const Text('Open Shop Reel'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Shop Reel'));
    await tester.pumpAndSettle();

    final playerFinder = find.byType(ProfileReelsPlayerScreen);
    expect(playerFinder, findsOneWidget);

    final scaffoldFinder = find.descendant(of: playerFinder, matching: find.byType(Scaffold));
    final Scaffold playerScaffold = tester.widget(scaffoldFinder);
    expect(playerScaffold.bottomNavigationBar, isNull);
    expect(find.byIcon(Icons.add), findsNothing);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    expect(find.text('Open Shop Reel'), findsOneWidget);
  });

  testWidgets('Shops with MyDD deal enabled show the MyDD deal badge icon on their avatar', (WidgetTester tester) async {
    final sampleShops = [
      {
        'username': 'kfc',
        'name': 'kfc',
        'category': 'Fast Food',
        'shopId': '',
        'isRewardEnabled': false,
      },
      {
        'username': 'Makkal Kadai',
        'name': 'Makkal Kadai',
        'category': 'Restaurant & Food',
        'shopId': '1389',
        'isRewardEnabled': true,
      },
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SearchTab(
            homeFeedData: const [],
            reelsData: const [],
            registeredRestaurants: sampleShops,
            onNavigateToReel: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();

    // Switch to Shops category chip (Shops (2))
    await tester.tap(find.text('Shops (2)'));
    await tester.pump();

    // Both shops should be rendered, and only Makkal Kadai has the MyDD deal icon badge
    expect(find.text('kfc'), findsOneWidget);
    expect(find.text('Makkal Kadai'), findsOneWidget);
    expect(find.byIcon(Icons.local_offer_rounded), findsOneWidget);
  });
}
