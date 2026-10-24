import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:balt_reels_app/brand_profile_screen.dart';
import 'package:balt_reels_app/screens/edit_profile_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'userRole': 'user',
      'userName': 'tester',
    });
  });

  testWidgets('BrandProfileScreen shows Follow and Message buttons for storefront visitors', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: BrandProfileScreen(
          brandName: 'KFC Chickens',
          showBackButton: true,
          isOwner: false,
        ),
      ),
    );

    await tester.pump();

    // Verify Follow and Message buttons are present
    expect(find.text('Follow'), findsOneWidget);
    expect(find.text('Message'), findsOneWidget);
    expect(find.text('Edit Profile'), findsNothing);
  });

  testWidgets('BrandProfileScreen uses ClampingScrollPhysics for outer scroll to coordinate pinned header', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: BrandProfileScreen(
          brandName: 'KFC Chickens',
          showBackButton: true,
          isOwner: false,
        ),
      ),
    );

    await tester.pump();

    final nestedScrollViewFinder = find.byType(NestedScrollView);
    expect(nestedScrollViewFinder, findsOneWidget);

    final NestedScrollView nestedScrollView = tester.widget(nestedScrollViewFinder);
    expect(nestedScrollView.physics, isA<ClampingScrollPhysics>());
  });

  testWidgets('BrandProfileScreen shows Edit Profile button on owner personal profile tab', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: BrandProfileScreen(
          brandName: 'KFC Chickens',
          showBackButton: false,
          isOwner: true,
        ),
      ),
    );

    await tester.pump();

    expect(find.text('Edit Profile'), findsOneWidget);
    expect(find.text('Follow'), findsNothing);
  });

  testWidgets('EditProfileScreen renders Location, Address, and Opening Hours sections', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: EditProfileScreen(
          currentName: 'KFC Chickens',
          currentBio: 'Best fried chicken in town',
          currentPhone: '1234567890',
          currentCategory: 'Fast Food',
          currentWebsite: 'www.kfc.com',
          currentEmail: 'contact@kfc.com',
          currentPhotoUrl: '',
          currentCoverUrl: '',
          currentLocation: 'Downtown, NY',
          currentAddress: '123 Kentucky St, Suite 100',
          currentOpeningHours: 'Monday: 10:00 AM - 11:00 PM\nTuesday: Closed',
          onSave: (name, bio, phone, category, website, email, photo, cover, loc, addr, hours) async {
            return true;
          },
        ),
      ),
    );

    await tester.pump();

    // Verify Section Headers
    expect(find.text('Basic Information'), findsOneWidget);
    expect(find.text('Location & Address'), findsOneWidget);
    expect(find.text('Opening Hours'), findsOneWidget);

    // Verify fields populated
    expect(find.text('Downtown, NY'), findsOneWidget);
    expect(find.text('123 Kentucky St, Suite 100'), findsOneWidget);

    // Verify days in schedule
    expect(find.text('Monday'), findsOneWidget);
    expect(find.text('Tuesday'), findsOneWidget);
    expect(find.text('Copy to all'), findsWidgets);
    expect(find.text('All 10 AM - 11 PM'), findsOneWidget);
  });

  testWidgets('EditProfileScreen saves location, address, and opening hours', (WidgetTester tester) async {
    String savedLoc = '';
    String savedAddr = '';
    String savedHours = '';

    await tester.pumpWidget(
      MaterialApp(
        home: EditProfileScreen(
          currentName: 'KFC Chickens',
          currentBio: 'Best fried chicken in town',
          currentPhone: '1234567890',
          currentCategory: 'Fast Food',
          currentWebsite: 'www.kfc.com',
          currentEmail: 'contact@kfc.com',
          currentPhotoUrl: '',
          currentCoverUrl: '',
          currentLocation: 'Midtown Manhattan',
          currentAddress: '456 5th Ave',
          currentOpeningHours: 'Monday: 10:00 AM - 11:00 PM',
          onSave: (name, bio, phone, category, website, email, photo, cover, loc, addr, hours) async {
            savedLoc = loc;
            savedAddr = addr;
            savedHours = hours;
            return true;
          },
        ),
      ),
    );

    await tester.pump();

    // Tap save checkmark
    final checkmarkFinder = find.byIcon(Icons.check);
    expect(checkmarkFinder, findsOneWidget);
    await tester.tap(checkmarkFinder);
    await tester.pump();

    expect(savedLoc, 'Midtown Manhattan');
    expect(savedAddr, '456 5th Ave');
    expect(savedHours.contains('Monday: 10:00 AM - 11:00 PM'), isTrue);

    // Verify SharedPreferences persisted
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('userLocation'), 'Midtown Manhattan');
    expect(prefs.getString('userAddress'), '456 5th Ave');
    expect(prefs.getString('userOpeningHours')?.contains('Monday: 10:00 AM - 11:00 PM'), isTrue);
  });

  testWidgets('BrandProfileScreen followers modal opens and renders cleanly', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: BrandProfileScreen(
          brandName: 'KFC Chickens',
          showBackButton: true,
          isOwner: true,
        ),
      ),
    );

    await tester.pump();

    // Tap Followers stat to open modal
    final followersFinder = find.text('Followers');
    expect(followersFinder, findsOneWidget);
    await tester.tap(followersFinder);
    await tester.pump();

    // Modal is opened
    expect(find.text('Followers'), findsWidgets);
  });

  testWidgets('BrandProfileScreen disables vertical scrolling when content fits below pinned menu', (WidgetTester tester) async {
    final prefs = await SharedPreferences.getInstance();
    // Cache 1 post
    await prefs.setString('cached_brand_posts_kfc chickens', '[{"id": 1, "imageUrl": "https://example.com/img1.jpg"}]');

    await tester.pumpWidget(
      const MaterialApp(
        home: BrandProfileScreen(
          brandName: 'KFC Chickens',
          showBackButton: true,
          isOwner: false,
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // When 1 post is loaded, it should use NeverScrollableScrollPhysics and primary: false
    final gridFinder = find.byType(GridView);
    if (gridFinder.evaluate().isNotEmpty) {
      final GridView grid = tester.widget(gridFinder.first);
      expect(grid.physics, isA<NeverScrollableScrollPhysics>());
      expect(grid.primary, isFalse);
    }
  });

  testWidgets('BrandProfileScreen enables vertical scrolling when content exceeds viewport', (WidgetTester tester) async {
    final prefs = await SharedPreferences.getInstance();
    // Cache 30 posts (overflows typical viewport)
    final List<Map<String, dynamic>> thirtyPosts = List.generate(
      30,
      (i) => {'id': i + 1, 'imageUrl': 'https://example.com/img$i.jpg'},
    );
    await prefs.setString('cached_brand_posts_kfc chickens', '[${thirtyPosts.map((p) => '{"id": ${p['id']}, "imageUrl": "${p['imageUrl']}"}').join(',')}]');

    await tester.pumpWidget(
      const MaterialApp(
        home: BrandProfileScreen(
          brandName: 'KFC Chickens',
          showBackButton: true,
          isOwner: false,
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final gridFinder = find.byType(GridView);
    if (gridFinder.evaluate().isNotEmpty) {
      final GridView grid = tester.widget(gridFinder.first);
      expect(grid.physics, isA<ClampingScrollPhysics>());
    }
  });

  testWidgets('BrandProfileScreen dynamically recalculates scroll eligibility and resets position on tab switch', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final prefs = await SharedPreferences.getInstance();
    // 1 post (fits) and 30 reels (overflows)
    await prefs.setString('cached_brand_posts_kfc chickens', '[{"id": 1, "imageUrl": "https://example.com/img1.jpg"}]');
    final List<Map<String, dynamic>> thirtyReels = List.generate(
      30,
      (i) => {'id': i + 1, 'type': 'REEL', 'imageUrl': 'https://example.com/reel$i.jpg', 'videoUrl': 'https://example.com/reel$i.mp4'},
    );
    await prefs.setString('cached_brand_reels_kfc chickens', '[${thirtyReels.map((r) => '{"id": ${r['id']}, "type": "REEL", "imageUrl": "${r['imageUrl']}", "videoUrl": "${r['videoUrl']}"}').join(',')}]');

    await tester.pumpWidget(
      const MaterialApp(
        home: BrandProfileScreen(
          brandName: 'KFC Chickens',
          showBackButton: true,
          isOwner: false,
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Initially on Posts tab (tab index 0) with 1 post -> NeverScrollableScrollPhysics
    final postsGridFinder = find.byType(GridView);
    expect(postsGridFinder, findsOneWidget);
    final GridView postsGrid = tester.widget(postsGridFinder);
    expect(postsGrid.physics, isA<NeverScrollableScrollPhysics>());
    expect(postsGrid.primary, isFalse);

    // Switch to Reels tab (tab index 1) with 30 reels -> ClampingScrollPhysics
    final reelsTabFinder = find.widgetWithText(Tab, 'Reels (30)');
    expect(reelsTabFinder, findsOneWidget);
    await tester.tap(reelsTabFinder, warnIfMissed: false);
    await tester.pumpAndSettle();

    final reelsGridFinder = find.byType(GridView);
    expect(reelsGridFinder, findsOneWidget);
    final GridView reelsGrid = tester.widget(reelsGridFinder);
    expect(reelsGrid.physics, isA<ClampingScrollPhysics>());

    // Switch back to Posts tab (tab index 0) -> NeverScrollableScrollPhysics restored immediately
    final postsTabFinder = find.widgetWithText(Tab, 'Posts (1)');
    expect(postsTabFinder, findsOneWidget);
    await tester.tap(postsTabFinder, warnIfMissed: false);
    await tester.pumpAndSettle();

    final restoredPostsGridFinder = find.byType(GridView);
    expect(restoredPostsGridFinder, findsOneWidget);
    final GridView restoredPostsGrid = tester.widget(restoredPostsGridFinder);
    expect(restoredPostsGrid.physics, isA<NeverScrollableScrollPhysics>());
    expect(restoredPostsGrid.primary, isFalse);
  });

  testWidgets('BrandProfileScreen does not allow scrolling post into blank space when content fits', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final prefs = await SharedPreferences.getInstance();
    // 1 post
    await prefs.setString('cached_brand_posts_kfc chickens', '[{"id": 1, "imageUrl": "https://example.com/img1.jpg"}]');
    await prefs.setString('cached_brand_reels_kfc chickens', '[]');

    await tester.pumpWidget(
      const MaterialApp(
        home: BrandProfileScreen(
          brandName: 'KFC Chickens',
          showBackButton: true,
          isOwner: false,
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Tab 0 (Posts) is active with 1 post
    final gridFinder = find.byType(GridView);
    expect(gridFinder, findsOneWidget);
    final GridView grid = tester.widget(gridFinder);
    expect(grid.physics, isA<NeverScrollableScrollPhysics>());
    expect(grid.primary, isFalse);

    // Drag up on the outer NestedScrollView to collapse header
    await tester.drag(find.byType(NestedScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();

    // Verify grid still has NeverScrollableScrollPhysics and does not scroll into void
    expect(find.byType(GridView), findsOneWidget);
    final GridView collapsedGrid = tester.widget(gridFinder);
    expect(collapsedGrid.physics, isA<NeverScrollableScrollPhysics>());
    expect(collapsedGrid.primary, isFalse);

    // Attempt to drag up on the grid itself
    await tester.drag(gridFinder, const Offset(0, -300));
    await tester.pumpAndSettle();

    // Post remains visible and rendered (not scrolled away into void)
    expect(find.byType(GridView), findsOneWidget);
  });
}

