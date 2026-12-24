import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:balt_reels_app/services/reels_recommendation_service.dart';
import 'package:balt_reels_app/widgets/home_feed_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final service = ReelsRecommendationService.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    service.clearAllForTest();
    FeedVideoManager.disposeAllPooledControllers();
    FeedVideoManager.maxPoolSize = 2;
    FeedVideoManager.maxPreloadAhead = 2;
    FeedVideoManager.isLowMemoryMode = false;
    FeedVideoManager.isSlowNetwork = false;
    await service.init();
  });

  group('Smart Reels Feed Priority & Recommendation Logic Tests', () {
    test(
      '1. Classifies and scores all 6 suggested ranking tiers accurately (Followed+Nearby > Followed > Nearby > Personalized > Trending > New Shop)',
      () {
        // Grant location permission and set user location to London (51.5074, -0.1278)
        service.updateUserLocation(
          lat: 51.5074,
          lng: -0.1278,
          city: 'London',
          permissionGranted: true,
        );
        // Follow 'ShopFollowedNearby' and 'ShopFollowedFar'
        service.syncFollowedShops(['ShopFollowedNearby', 'ShopFollowedFar']);
        // Like 'ShopLiked' to trigger personalized interest
        service.recordReelInteraction({
          'id': '999',
          'username': 'ShopLiked',
          'category': 'Artisan Pizza',
          'caption': 'Fresh woodfired #pizza',
        }, isLiked: true);

        final rawReels = <Map<String, dynamic>>[
          {
            'id': '101',
            'username': 'NewIndieBakery',
            'videoUrl': 'https://example.com/r101.mp4',
            'caption': 'Just opened our doors today!',
            'likes': '1',
            'views': '10',
            'isNewShop': true,
            'shopLatitude': 53.4808, // Manchester (far)
            'shopLongitude': -2.2426,
          },
          {
            'id': '102',
            'username': 'ViralBurgerSpot',
            'videoUrl': 'https://example.com/r102.mp4',
            'caption': 'Mega smash burger challenge',
            'likes': '150',
            'comments': '45',
            'shares': '30',
            'swipes': '80',
            'views': '5000',
            'shopLatitude': 53.4808, // Far
            'shopLongitude': -2.2426,
          },
          {
            'id': '103',
            'username': 'ShopLiked',
            'videoUrl': 'https://example.com/r103.mp4',
            'caption': 'Neapolitan #pizza straight from the oven',
            'category': 'Artisan Pizza',
            'likes': '5',
            'views': '40',
            'shopLatitude': 53.4808, // Far
            'shopLongitude': -2.2426,
          },
          {
            'id': '104',
            'username': 'LocalLondonCafe',
            'videoUrl': 'https://example.com/r104.mp4',
            'caption': 'Morning espresso in Soho London',
            'likes': '2',
            'views': '20',
            'shopLatitude': 51.5136, // ~0.8 km away in London
            'shopLongitude': -0.1365,
          },
          {
            'id': '105',
            'username': 'ShopFollowedFar',
            'videoUrl': 'https://example.com/r105.mp4',
            'caption': 'Our special menu in Edinburgh',
            'likes': '4',
            'views': '30',
            'shopLatitude': 55.9533, // Far
            'shopLongitude': -3.1883,
          },
          {
            'id': '106',
            'username': 'ShopFollowedNearby',
            'videoUrl': 'https://example.com/r106.mp4',
            'caption': 'Exclusive London deal for our followers',
            'likes': '4',
            'views': '30',
            'shopLatitude': 51.5090, // ~0.2 km away in London
            'shopLongitude': -0.1280,
          },
        ];

        final ranked = service.rankAndInterleaveReels(rawReels);
        expect(ranked.length, 6);

        final byId = {for (final r in ranked) r['id'].toString(): r};

        // Verify each reel was assigned its exact expected tier (1..6)
        expect(byId['106']!['recommendationTier'], 1); // Followed + Nearby
        expect(byId['106']!['recommendationCategory'], 'followed_nearby');

        expect(byId['105']!['recommendationTier'], 2); // Followed only
        expect(byId['105']!['recommendationCategory'], 'followed');

        expect(byId['104']!['recommendationTier'], 3); // Nearby only
        expect(byId['104']!['recommendationCategory'], 'nearby');

        expect(byId['103']!['recommendationTier'], 4); // Personalized
        expect(byId['103']!['recommendationCategory'], 'personalized');

        expect(byId['102']!['recommendationTier'], 5); // Trending
        expect(byId['102']!['recommendationCategory'], 'trending');

        expect(byId['101']!['recommendationTier'], 6); // New shop discovery
        expect(byId['101']!['recommendationCategory'], 'new_shop');

        // Verify synergy score: Followed + Nearby score > Followed score > Nearby score
        final scoreFollowedNearby =
            byId['106']!['recommendationScore'] as double;
        final scoreFollowedOnly =
            byId['105']!['recommendationScore'] as double;
        final scoreNearbyOnly = byId['104']!['recommendationScore'] as double;

        expect(scoreFollowedNearby, greaterThan(scoreFollowedOnly));
        expect(scoreFollowedOnly, greaterThan(scoreNearbyOnly));

        // Verify the first 3 slots of the interleaved feed prioritize Followed+Nearby, Followed, and Nearby
        expect(ranked[0]['id'], '106'); // Slot 1: Followed + Nearby
        expect(ranked[1]['id'], '105'); // Slot 2: Followed
        expect(ranked[2]['id'], '104'); // Slot 3: Nearby
      },
    );

    test(
      '2. Location permission check: when denied, ignores location and ranks using followed shops and personalized recommendations',
      () async {
        final granted = await service.requestLocationPermission(
          customRequester: () async => PermissionStatus.denied,
        );
        expect(granted, isFalse);
        expect(service.locationPermissionGranted, isFalse);

        // Even if coordinates were previously stored, they must not be exposed or used when permission is denied
        service.updateUserLocation(
          lat: 51.5074,
          lng: -0.1278,
          city: 'London',
          permissionGranted: false,
        );
        expect(service.userLat, isNull);
        expect(service.userLng, isNull);
        expect(service.userCity, isEmpty);

        final queryParams = service.buildFeedQueryParameters(
          limit: 15,
          offset: 0,
        );
        expect(queryParams['locationGranted'], 'false');
        expect(queryParams.containsKey('lat'), isFalse);
        expect(queryParams.containsKey('lng'), isFalse);
        expect(queryParams.containsKey('city'), isFalse);

        service.syncFollowedShops(['FollowedBrand']);
        service.recordReelWatch({
          'id': '50',
          'username': 'CoffeeRoasters',
          'category': 'Coffee & Cafe',
          'caption': 'Specialty #coffee beans',
        });

        final reels = <Map<String, dynamic>>[
          {
            'id': '1',
            'username': 'NearbyLondonShop',
            'videoUrl': 'https://example.com/1.mp4',
            'shopLocation': 'London',
            'shopLatitude': 51.5074,
            'shopLongitude': -0.1278,
            'likes': '2',
          },
          {
            'id': '2',
            'username': 'CoffeeRoasters',
            'videoUrl': 'https://example.com/2.mp4',
            'category': 'Coffee & Cafe',
            'caption': 'Freshly brewed #coffee',
            'likes': '5',
          },
          {
            'id': '3',
            'username': 'FollowedBrand',
            'videoUrl': 'https://example.com/3.mp4',
            'caption': 'New collection out now',
            'likes': '3',
          },
        ];

        final ranked = service.rankAndInterleaveReels(reels);
        // FollowedBrand should be first (Tier 2), CoffeeRoasters personalized (Tier 4),
        // and NearbyLondonShop should NOT be classified as nearby since permission was denied.
        expect(ranked.first['username'], 'FollowedBrand');
        final nearbyShopReel =
            ranked.firstWhere((r) => r['username'] == 'NearbyLondonShop');
        expect(nearbyShopReel['isNearbyShop'], isFalse);
        expect(nearbyShopReel['recommendationTier'], isNot(1));
        expect(nearbyShopReel['recommendationTier'], isNot(3));
      },
    );

    test(
      '3. Excludes expired deals, suspended shops, and unavailable content',
      () {
        final now = DateTime(2026, 10, 27, 12, 0);
        final reels = <Map<String, dynamic>>[
          {
            'id': '201',
            'username': 'SuspendedMerchant',
            'videoUrl': 'https://example.com/201.mp4',
            'shopStatus': 'suspended',
          },
          {
            'id': '202',
            'username': 'RemovedContentShop',
            'videoUrl': 'https://example.com/202.mp4',
            'status': 'removed',
          },
          {
            'id': '203',
            'username': 'UnpublishedShop',
            'videoUrl': 'https://example.com/203.mp4',
            'adminPublished': false,
          },
          {
            'id': '204',
            'username': 'EmptyVideoShop',
            'videoUrl': '   ',
          },
          {
            'id': '205',
            'username': 'ExpiredDealShop',
            'videoUrl': 'https://example.com/205.mp4',
            'dealTitle': '50% OFF',
            'dealExpiry': '2026-10-20T10:00:00.000',
          },
          {
            'id': '206',
            'username': 'ActiveValidShop',
            'videoUrl': 'https://example.com/206.mp4',
            'dealTitle': '20% OFF Today',
            'dealExpiry': '2026-10-30T23:59:00.000',
          },
        ];

        final ranked = service.rankAndInterleaveReels(
          reels,
          excludeExpiredDealReels: true,
          now: now,
        );

        expect(ranked.length, 1);
        expect(ranked.first['id'], '206');
        expect(ranked.first['username'], 'ActiveValidShop');
      },
    );

    test(
      '4. Deduplicates identical reels and demotes already-watched reels behind unseen reels',
      () {
        // Mark reel '301' as already watched
        service.recordReelWatch({
          'id': '301',
          'username': 'ShopA',
          'videoUrl': 'https://example.com/301.mp4',
        });

        final reels = <Map<String, dynamic>>[
          {
            'id': '301',
            'username': 'ShopA',
            'videoUrl': 'https://example.com/301.mp4',
            'likes': '100',
          },
          {
            'id': '301', // Duplicate ID
            'username': 'ShopA',
            'videoUrl': 'https://example.com/301.mp4',
            'likes': '100',
          },
          {
            'id': '302',
            'username': 'ShopB',
            'videoUrl': 'https://example.com/302.mp4',
            'likes': '10',
          },
          {
            'id': '303', // Duplicate media URL for ShopB
            'username': 'ShopB',
            'videoUrl': 'https://example.com/302.mp4',
            'likes': '10',
          },
        ];

        final ranked = service.rankAndInterleaveReels(reels);
        // Should deduplicate 4 items down to 2 unique reels ('302' and '301')
        expect(ranked.length, 2);
        // Unseen reel '302' must appear before already-seen reel '301'
        expect(ranked[0]['id'], '302');
        expect(ranked[1]['id'], '301');
      },
    );

    test(
      '5. Dynamically updates upcoming feed when user follows a shop without interrupting current reel',
      () {
        final currentFeed = <Map<String, dynamic>>[
          {
            'id': '401',
            'username': 'CurrentlyPlayingShop',
            'videoUrl': 'https://example.com/401.mp4',
            'likes': '50',
          },
          {
            'id': '402',
            'username': 'RandomTrendingShop',
            'videoUrl': 'https://example.com/402.mp4',
            'likes': '80',
            'views': '1000',
          },
          {
            'id': '403',
            'username': 'NewlyFollowedShop',
            'videoUrl': 'https://example.com/403.mp4',
            'likes': '2',
            'views': '15',
          },
        ];

        // User is currently watching index 0 ('401') and follows 'NewlyFollowedShop'
        service.recordFollowChange('NewlyFollowedShop', true);

        final updatedFeed = service.rerankUpcomingReels(
          currentFeed,
          focusedIndex: 0,
        );

        // Index 0 must remain untouched so video playback is not interrupted
        expect(updatedFeed[0]['id'], '401');
        // Index 1 (next upcoming reel) is now 'NewlyFollowedShop' ('403')!
        expect(updatedFeed[1]['id'], '403');
        expect(updatedFeed[1]['isFollowedShop'], isTrue);
        expect(updatedFeed[2]['id'], '402');
      },
    );

    test(
      '6. Per-user personalization isolation: Two different users receive different personalized feeds',
      () async {
        final candidatePool = <Map<String, dynamic>>[
          {
            'id': '501',
            'username': 'SushiMasterTokyo',
            'videoUrl': 'https://example.com/501.mp4',
            'category': 'Sushi & Japanese',
            'caption': 'Fresh salmon #sushi rolls',
            'likes': '10',
            'views': '100',
          },
          {
            'id': '502',
            'username': 'BurgerBarnGrill',
            'videoUrl': 'https://example.com/502.mp4',
            'category': 'Burgers & Grill',
            'caption': 'Double cheese #burger smash',
            'likes': '10',
            'views': '100',
          },
          {
            'id': '503',
            'username': 'VeganGreenBowl',
            'videoUrl': 'https://example.com/503.mp4',
            'category': 'Vegan & Healthy',
            'caption': 'Organic #vegan smoothie bowl',
            'likes': '10',
            'views': '100',
          },
        ];

        // User A loves Sushi & follows SushiMasterTokyo
        await service.setActiveUser(
          userId: '101',
          username: 'alice_user',
          email: 'alice@example.com',
        );
        service.syncFollowedShops(['SushiMasterTokyo']);
        service.recordReelInteraction(candidatePool[0], isLiked: true, isShared: true);
        final feedForUserA = service.rankAndInterleaveReels(candidatePool);

        // User B loves Burgers, follows BurgerBarnGrill, and skips Sushi
        await service.setActiveUser(
          userId: '202',
          username: 'bob_user',
          email: 'bob@example.com',
        );
        expect(service.followedShops.contains('sushimastertokyo'), isFalse);
        service.syncFollowedShops(['BurgerBarnGrill']);
        service.recordVideoCompleted({
          'id': '500',
          'username': 'BurgerBarnGrill',
          'category': 'Burgers & Grill',
          'caption': 'Classic smash #burger',
        }, watchTimeMs: 18000);
        service.recordReelSkip({
          'id': '499',
          'username': 'SushiMasterTokyo',
          'category': 'Sushi & Japanese',
          'caption': 'Tuna #sushi roll',
        }, watchTimeMs: 600);
        final feedForUserB = service.rankAndInterleaveReels(candidatePool);

        // User A's top reel is SushiMasterTokyo ('501'), while User B's top reel is BurgerBarnGrill ('502')
        expect(feedForUserA.first['id'], '501');
        expect(feedForUserB.first['id'], '502');
        expect(feedForUserA.first['id'], isNot(equals(feedForUserB.first['id'])));

        // Switching back to User A restores User A's profile and ranking
        await service.setActiveUser(
          userId: '101',
          username: 'alice_user',
          email: 'alice@example.com',
        );
        expect(service.followedShops.contains('sushimastertokyo'), isTrue);
        final feedForUserAAgain = service.rankAndInterleaveReels(candidatePool);
        expect(feedForUserAAgain.first['id'], '501');
      },
    );

    test(
      '7. Watch time, completed videos, shares, and skips adjust personalized ranking',
      () async {
        await service.setActiveUser(userId: '303', username: 'charlie');

        // Record completed video & share on DessertHeaven, and repeated quick skips on SpicyTacoTruck
        service.recordVideoCompleted({
          'id': '600',
          'username': 'DessertHeaven',
          'category': 'Desserts & Bakery',
          'caption': 'Warm chocolate #cake',
        }, watchTimeMs: 22000);
        service.recordReelInteraction({
          'id': '600',
          'username': 'DessertHeaven',
          'category': 'Desserts & Bakery',
          'caption': 'Warm chocolate #cake',
        }, isLiked: true, isShared: true);

        service.recordReelSkip({
          'id': '609',
          'username': 'SpicyTacoTruck',
          'category': 'Mexican Street Food',
          'caption': 'Hot #tacos',
        }, watchTimeMs: 500);
        service.recordReelSkip({
          'id': '610',
          'username': 'SpicyTacoTruck',
          'category': 'Mexican Street Food',
          'caption': 'Hot #tacos',
        }, watchTimeMs: 700);

        final reels = <Map<String, dynamic>>[
          {
            'id': '601',
            'username': 'SpicyTacoTruck',
            'videoUrl': 'https://example.com/601.mp4',
            'category': 'Mexican Street Food',
            'caption': 'Extra spicy #tacos today',
            'likes': '15',
            'views': '120',
          },
          {
            'id': '602',
            'username': 'DessertHeaven',
            'videoUrl': 'https://example.com/602.mp4',
            'category': 'Desserts & Bakery',
            'caption': 'NewBelgian waffle #cake special',
            'likes': '15',
            'views': '120',
          },
        ];

        final ranked = service.rankAndInterleaveReels(reels);
        expect(ranked.first['id'], '602');
        final dessertScore = ranked[0]['recommendationScore'] as double;
        final skippedTacoScore = ranked[1]['recommendationScore'] as double;
        expect(dessertScore, greaterThan(skippedTacoScore));
      },
    );

    test(
      '8. Cold-start user fallback and Home refresh rotation avoid repeating top reels',
      () async {
        await service.setActiveUser(userId: '404', username: 'new_cold_start_user');
        expect(service.isColdStartUser, isTrue);

        final reels = <Map<String, dynamic>>[
          {
            'id': '701',
            'username': 'LowEngagementShop',
            'videoUrl': 'https://example.com/701.mp4',
            'likes': '1',
            'views': '5',
            'createdAt': '2026-10-01T10:00:00.000',
          },
          {
            'id': '702',
            'username': 'TrendingPopularShop',
            'videoUrl': 'https://example.com/702.mp4',
            'likes': '320',
            'comments': '45',
            'shares': '60',
            'views': '8500',
            'createdAt': DateTime.now().subtract(const Duration(hours: 3)).toIso8601String(),
          },
          {
            'id': '703',
            'username': 'SecondPopularShop',
            'videoUrl': 'https://example.com/703.mp4',
            'likes': '190',
            'comments': '20',
            'shares': '25',
            'views': '4200',
            'createdAt': DateTime.now().subtract(const Duration(hours: 5)).toIso8601String(),
          },
        ];

        final initialRanked = service.rankAndInterleaveReels(reels);
        // Cold-start user gets popular recent reel first
        expect(initialRanked.first['id'], '702');

        // User refreshes Home after seeing '702' at the top
        service.prepareForHomeRefresh(visibleTopReels: [initialRanked.first]);
        final refreshedRanked = service.rankAndInterleaveReels(reels);

        // Unseen '703' now ranks ahead of already-seen '702' on refresh
        expect(refreshedRanked.first['id'], '703');
      },
    );

    test(
      '9. Configurable weighted ranking model, seen penalty (not hard exclusion when content is limited), and creator diversity',
      () {
        // Configure custom weights
        service.configureWeights(
          service.weights.copyWith(
            followedShopWeight: 900.0,
            creatorDiversityDecayWeight: 200.0,
            seenPenaltyWeight: 1800.0,
          ),
        );
        expect(service.weights.followedShopWeight, 900.0);

        // Mark all 2 reels as seen — when content is limited, seen reels must still be returned (penalized, not excluded)
        final limitedReels = <Map<String, dynamic>>[
          {
            'id': '801',
            'username': 'ShopAlpha',
            'videoUrl': 'https://example.com/801.mp4',
            'likes': '25',
          },
          {
            'id': '802',
            'username': 'ShopBeta',
            'videoUrl': 'https://example.com/802.mp4',
            'likes': '50',
          },
        ];
        service.markReelSeen(limitedReels[0]);
        service.markReelSeen(limitedReels[1]);

        final limitedRanked = service.rankAndInterleaveReels(limitedReels);
        expect(limitedRanked.length, 2);
        expect(
          limitedRanked.first['recommendationScore'] as double,
          lessThan(0.0), // Penalized by seenPenaltyWeight, but still returned
        );

        // Creator diversity test: 4 reels from DominantShop and 2 reels from OtherShops
        final diversityPool = <Map<String, dynamic>>[
          {
            'id': '811',
            'username': 'DominantShop',
            'videoUrl': 'https://example.com/811.mp4',
            'likes': '500',
          },
          {
            'id': '812',
            'username': 'DominantShop',
            'videoUrl': 'https://example.com/812.mp4',
            'likes': '490',
          },
          {
            'id': '813',
            'username': 'DominantShop',
            'videoUrl': 'https://example.com/813.mp4',
            'likes': '480',
          },
          {
            'id': '814',
            'username': 'OtherShopOne',
            'videoUrl': 'https://example.com/814.mp4',
            'likes': '100',
          },
          {
            'id': '815',
            'username': 'OtherShopTwo',
            'videoUrl': 'https://example.com/815.mp4',
            'likes': '90',
          },
        ];

        final diverseRanked = service.rankAndInterleaveReels(diversityPool);
        expect(diverseRanked.length, 5);
        // First 2 slots must NOT both belong to DominantShop when other creators are available
        expect(
          diverseRanked[0]['username'] == 'DominantShop' &&
              diverseRanked[1]['username'] == 'DominantShop',
          isFalse,
        );
      },
    );

    test(
      '10. Video controller pool, adaptive preloading (slow network / memory / size), swipe reuse, distant disposal, and rapid swipe cancellation',
      () async {
        final reels = <Map<String, dynamic>>[
          {
            'id': '901',
            'type': 'REEL',
            'username': 'Shop1',
            'videoUrl': 'https://res.cloudinary.com/demo/video/upload/v1/r901.mp4',
          },
          {
            'id': '902',
            'type': 'REEL',
            'username': 'Shop2',
            'videoUrl': 'https://res.cloudinary.com/demo/video/upload/v1/r902.mp4',
          },
          {
            'id': '903',
            'type': 'REEL',
            'username': 'Shop3',
            'videoUrl': 'https://res.cloudinary.com/demo/video/upload/v1/r903.mp4',
          },
          {
            'id': '904',
            'type': 'REEL',
            'username': 'Shop4',
            'videoUrl': 'https://res.cloudinary.com/demo/video/upload/v1/r904.mp4',
          },
        ];

        // Normal network: preloads 2 adjacent reels (indices 1 and 2)
        expect(FeedVideoManager.computeAdaptivePreloadCount(apiLatencyMs: 120), 2);
        await FeedVideoManager.preloadAdjacentReels(reels, 0, metadataOnly: true);
        expect(FeedVideoManager.pooledControllerCount, 2);
        expect(FeedVideoManager.isUrlPrepared(reels[1]['videoUrl']), isTrue);
        expect(FeedVideoManager.isUrlPrepared(reels[2]['videoUrl']), isTrue);

        // Slow network or high buffering ratio reduces preload count to 1
        FeedVideoManager.isSlowNetwork = true;
        expect(FeedVideoManager.computeAdaptivePreloadCount(), 1);
        FeedVideoManager.isSlowNetwork = false;
        expect(
          FeedVideoManager.computeAdaptivePreloadCount(bufferingRatio: 0.50),
          1,
        );

        // Low memory mode reduces preload count to 0
        FeedVideoManager.isLowMemoryMode = true;
        expect(FeedVideoManager.computeAdaptivePreloadCount(), 0);
        FeedVideoManager.isLowMemoryMode = false;

        // Swiping to index 1 reuses prepared controller slot & preloads index 2 and 3, disposing distant index 0
        FeedVideoManager.takePreparedController(reels[1]['videoUrl']);
        expect(FeedVideoManager.isUrlPrepared(reels[1]['videoUrl']), isFalse);
        await FeedVideoManager.preloadAdjacentReels(reels, 2, metadataOnly: true);
        FeedVideoManager.disposeDistantControllers(2, keepBehind: 0);
        expect(FeedVideoManager.isUrlPrepared(reels[0]['videoUrl']), isFalse);
        expect(FeedVideoManager.isUrlPrepared(reels[3]['videoUrl']), isTrue);

        // Rapid swipes increment preload generation token to cancel stale requests
        final tokenBefore = FeedVideoManager.preloadGenerationToken;
        final tokenAfter = FeedVideoManager.cancelInFlightPreloads();
        expect(tokenAfter, greaterThan(tokenBefore));
      },
    );

    test(
      '11. Cursor-based pagination, merge without duplicate IDs or playback reset, and retaining feed on empty refresh',
      () {
        // Update cursor state
        service.updatePaginationCursor(nextCursor: 'cursor_page_2', hasMore: true);
        expect(service.nextCursor, 'cursor_page_2');
        expect(service.hasMore, isTrue);

        final page2Params = service.buildFeedQueryParameters(
          limit: 15,
          offset: 15,
          isRefresh: false,
        );
        expect(page2Params['cursor'], 'cursor_page_2');

        // Refresh clears cursor and requests fresh top page
        service.prepareForHomeRefresh();
        expect(service.nextCursor, isNull);
        expect(service.hasMore, isTrue);

        final existingItem1 = <String, dynamic>{
          'id': '1001',
          'username': 'ActiveShop',
          'videoUrl': 'https://example.com/1001.mp4',
          'likes': '10',
        };
        final existingItem2 = <String, dynamic>{
          'id': '1002',
          'username': 'SecondShop',
          'videoUrl': 'https://example.com/1002.mp4',
          'likes': '20',
        };
        final existingFeed = <Map<String, dynamic>>[existingItem1, existingItem2];

        // When incoming refresh is empty (offline / no new content), retain existing feed
        final retained = service.mergeAndDeduplicateFeeds(
          existingFeed: existingFeed,
          incomingReels: const [],
        );
        expect(retained.length, 2);
        expect(retained[0]['id'], '1001');

        // Merge fresh candidates during playback: updates existing map in-place, deduplicates,
        // and keeps activePlayingReelId in its current slot (index 0) to prevent playback reset
        final incomingRefresh = <Map<String, dynamic>>[
          {
            'id': '1003',
            'username': 'BrandNewShop',
            'videoUrl': 'https://example.com/1003.mp4',
            'likes': '50',
          },
          {
            'id': '1001',
            'username': 'ActiveShop',
            'videoUrl': 'https://example.com/1001.mp4',
            'likes': '15', // Updated like count from server
          },
          {
            'id': '1003', // Duplicate ID in incoming
            'username': 'BrandNewShop',
            'videoUrl': 'https://example.com/1003.mp4',
            'likes': '50',
          },
        ];

        final merged = service.mergeAndDeduplicateFeeds(
          existingFeed: existingFeed,
          incomingReels: incomingRefresh,
          activePlayingReelId: '1001',
          isLoadMore: false,
        );

        expect(merged.length, 3); // 1001, 1003, 1002 (no duplicate 1003)
        expect(merged[0]['id'], '1001'); // Active playing reel stayed at index 0
        expect(identical(merged[0], existingItem1), isTrue); // In-place map reference preserved
        expect(merged[0]['likes'], '15'); // Server metadata updated in-place
      },
    );

    test(
      '12. Measures cold-start time, TTFF, swipe-to-play latency, buffering ratio, API latency, memory usage, and CDN URL optimization',
      () {
        final metrics = service.metrics;
        metrics.markColdStartBegin(timestampMs: 1000);
        metrics.recordCachedFeedRendered(timestampMs: 1035);
        expect(metrics.coldStartToCacheRenderMs, 35);

        metrics.recordTimeToFirstFrame(140);
        expect(metrics.firstFrameTimeMs, 140);

        metrics.markSwipeStarted(timestampMs: 2000);
        metrics.recordSwipePlaybackStarted(timestampMs: 2045);
        expect(metrics.lastSwipeToPlayLatencyMs, 45);
        expect(metrics.averageSwipeToPlayLatencyMs, 45.0);

        metrics.recordPlaybackWatchTime(10000);
        metrics.recordBufferingEvent(500);
        expect(metrics.bufferingRatio, closeTo(500 / 10500, 0.001));

        metrics.recordApiLatency(180);
        expect(metrics.lastApiLatencyMs, 180);

        FeedVideoManager.registerPreparedUrl('https://res.cloudinary.com/demo/video/upload/v1/a.mp4', reelIndex: 1);
        expect(metrics.pooledControllersCount, 1);
        expect(metrics.estimatedControllerMemoryMb, closeTo(18.0, 0.1));

        final snap = metrics.toSnapshot();
        expect(snap['coldStartToCacheRenderMs'], 35);
        expect(snap['firstFrameTimeMs'], 140);
        expect(snap['lastApiLatencyMs'], 180);

        // CDN URL optimization
        final cdnVideo = optimizeMediaUrlForCdn(
          'http://res.cloudinary.com/demo/video/upload/v1/sample.mp4',
          isVideo: true,
        );
        expect(cdnVideo, startsWith('https://res.cloudinary.com/'));
        expect(cdnVideo, contains('/upload/q_auto,vc_auto/'));

        // Logout / account switch cleanup
        FeedVideoManager.disposeAllPooledControllers();
        expect(FeedVideoManager.pooledControllerCount, 0);
      },
    );

    test(
      '13. Cache-first playback readiness: shows only verified ready reels, skips unready high-ranked reel temporarily, and inserts it in rank order without interrupting active reel',
      () {
        // User follows TopFollowedShop (Rank #1) and SecondFollowedShop (Rank #2)
        service.syncFollowedShops(['TopFollowedShop', 'SecondFollowedShop']);
        service.recordReelInteraction({
          'id': '900',
          'username': 'TopFollowedShop',
          'category': 'Burgers',
        }, isLiked: true, isShared: true);

        final rawCandidates = <Map<String, dynamic>>[
          {
            'id': '1101', // Rank #1 (TopFollowedShop + liked + shared), but NOT cached yet!
            'type': 'REEL',
            'username': 'TopFollowedShop',
            'videoUrl': 'https://example.com/1101.mp4',
            'category': 'Burgers',
            'likes': '200',
          },
          {
            'id': '1102', // Rank #2 (SecondFollowedShop), cached & verified ready!
            'type': 'REEL',
            'username': 'SecondFollowedShop',
            'videoUrl': 'https://example.com/1102.mp4',
            'likes': '50',
          },
          {
            'id': '1103', // Rank #3 (TrendingShop), cached & verified ready!
            'type': 'REEL',
            'username': 'TrendingShop',
            'videoUrl': 'https://example.com/1103.mp4',
            'likes': '20',
          },
        ];

        // Mark ONLY 1102 and 1103 as locally cached and verified; 1101 is still downloading
        expect(
          service.verifyAndMarkReelReady(
            rawCandidates[1],
            localFilePath: '/cache/reels/1102.mp4',
            fileSizeBytes: 250000,
          ),
          isTrue,
        );
        expect(
          service.verifyAndMarkReelReady(
            rawCandidates[2],
            localFilePath: '/cache/reels/1103.mp4',
            fileSizeBytes: 180000,
          ),
          isTrue,
        );

        final partitioned = service.partitionRankedReelsByReadiness(rawCandidates);
        final readyFeed = partitioned['ready']!;
        final pendingQueue = partitioned['pending']!;

        // 1101 is Rank #0 (highest-ranked), 1102 is Rank #1, 1103 is Rank #2
        // Because 1101 is not cached yet, it is skipped temporarily and queued in pending!
        expect(readyFeed.map((r) => r['id']).toList(), ['1102', '1103']);
        expect(pendingQueue.map((r) => r['id']).toList(), ['1101']);
        expect(pendingQueue.first['rankOrder'], 0);

        // Now user is actively watching index 0 ('1102') while '1101' finishes background caching & verification
        final unverifiedInsert = service.insertReadyReelIntoFeed(
          currentFeed: readyFeed,
          readyReel: pendingQueue.first, // Still unverified!
          activePlayingIndex: 0,
        );
        // Unverified reel must NEVER be inserted into the feed
        expect(unverifiedInsert.map((r) => r['id']).toList(), ['1102', '1103']);

        // Verify and mark '1101' as ready
        final verified1101 = service.verifyAndMarkReelReady(
          pendingQueue.first,
          localFilePath: '/cache/reels/1101.mp4',
          fileSizeBytes: 420000,
        );
        expect(verified1101, isTrue);
        expect(service.pendingRankedReels, isEmpty);

        // Insert '1101' into the feed while '1102' is playing at index 0:
        // - '1102' stays at index 0 (never interrupted)
        // - '1101' (rankOrder 0) is inserted at index 1 ahead of '1103' (rankOrder 2)!
        final updatedFeed = service.insertReadyReelIntoFeed(
          currentFeed: readyFeed,
          readyReel: rawCandidates[0],
          activePlayingIndex: 0,
          activePlayingReelId: '1102',
        );
        expect(updatedFeed.map((r) => r['id']).toList(), ['1102', '1101', '1103']);
      },
    );

    test(
      '14. Playability verification (rejects 0-byte/HTML error files), download retries, LRU storage limit enforcement, and per-user cache isolation',
      () async {
        await service.setActiveUser(userId: '777', username: 'cache_user_one');

        final corruptReel = <String, dynamic>{
          'id': '1201',
          'type': 'REEL',
          'username': 'ShopCorrupt',
          'videoUrl': 'https://example.com/1201.mp4',
        };

        // 1. Reject 0-byte or tiny files (< minValidVideoFileBytes)
        expect(
          service.verifyAndMarkReelReady(
            corruptReel,
            localFilePath: '/cache/1201_tiny.mp4',
            fileSizeBytes: 120,
          ),
          isFalse,
        );
        expect(service.isReelReadyToPlay(corruptReel), isFalse);

        // 2. Reject HTML error payload masquerading as a downloaded file
        final htmlHeader = '<!DOCTYPE html><html>Error</html>'.codeUnits;
        expect(
          service.verifyAndMarkReelReady(
            corruptReel,
            localFilePath: '/cache/1201_html.mp4',
            fileSizeBytes: 8192,
            headerBytes: htmlHeader,
          ),
          isFalse,
        );
        expect(service.isReelReadyToPlay(corruptReel), isFalse);

        // 3. Track download failures and enforce maxDownloadRetries
        service.maxDownloadRetries = 3;
        expect(service.canRetryDownload('1201'), isTrue);
        expect(service.recordDownloadFailure('1201', reel: corruptReel), 1);
        expect(service.recordDownloadFailure('1201', reel: corruptReel), 2);
        expect(service.canRetryDownload('1201'), isTrue);
        expect(service.recordDownloadFailure('1201', reel: corruptReel), 3);
        expect(service.canRetryDownload('1201'), isFalse);

        // 4. Storage limit enforcement via LRU eviction
        service.maxVideoCacheStorageBytes = 10000; // 10 KB limit for test
        final r1 = {'id': '1301', 'type': 'REEL', 'username': 'S1', 'videoUrl': 'https://example.com/1301.mp4'};
        final r2 = {'id': '1302', 'type': 'REEL', 'username': 'S2', 'videoUrl': 'https://example.com/1302.mp4'};
        final r3 = {'id': '1303', 'type': 'REEL', 'username': 'S3', 'videoUrl': 'https://example.com/1303.mp4'};

        expect(service.verifyAndMarkReelReady(r1, localFilePath: '/c/1301.mp4', fileSizeBytes: 4000), isTrue);
        expect(service.verifyAndMarkReelReady(r2, localFilePath: '/c/1302.mp4', fileSizeBytes: 4000), isTrue);
        expect(service.currentCachedVideoBytes, 8000);

        // Touch r1 so r2 becomes the least-recently-used entry
        expect(service.isReelReadyToPlay(r1), isTrue);

        // Adding r3 (4000 bytes -> 12000 > 10000) evicts LRU r2 while keeping r1 and r3
        expect(service.verifyAndMarkReelReady(r3, localFilePath: '/c/1303.mp4', fileSizeBytes: 4000), isTrue);
        expect(service.currentCachedVideoBytes, lessThanOrEqualTo(10000));
        expect(service.verifiedVideoPaths.containsKey('1301'), isTrue);
        expect(service.verifiedVideoPaths.containsKey('1302'), isFalse);
        expect(service.verifiedVideoPaths.containsKey('1303'), isTrue);

        // 5. Per-user cache isolation: switching to User 2 has a separate verified cache state
        await service.setActiveUser(userId: '888', username: 'cache_user_two');
        expect(service.verifiedVideoPaths.containsKey('1301'), isFalse);
        expect(service.currentCachedVideoBytes, 0);
      },
    );

    test(
      '15. Followed shop newly posted reels/posts show FIRST on Home, then revert to previous logic after refresh until a newer post arrives',
      () async {
        await service.setActiveUser(userId: '999', username: 'home_follow_tester');
        service.syncFollowedShops(['Makkal Kadai', 'Vithusan Convenience']);

        final now = DateTime.utc(2026, 12, 23, 18, 0, 0);
        // Simulate previous logic ranking where Vithusan (nearby/high engagement) ranked ahead of Makkal Kadai's brand-new reel #412
        final rankedByPreviousLogic = <Map<String, dynamic>>[
          {
            'id': '405',
            'type': 'POST',
            'username': 'Vithusan Convenience',
            'imageUrl': 'https://example.com/405.jpg',
            'isFollowedShop': true,
            'createdAt': now.subtract(const Duration(days: 2)).toIso8601String(),
          },
          {
            'id': '375',
            'type': 'REEL',
            'username': 'kfc',
            'videoUrl': 'https://example.com/375.mp4',
            'isFollowedShop': false,
            'createdAt': now.subtract(const Duration(days: 5)).toIso8601String(),
          },
          {
            'id': '412',
            'type': 'REEL',
            'username': 'Makkal Kadai',
            'videoUrl': 'https://example.com/412.mp4',
            'isFollowedShop': true,
            'isFreshFollowedPriority': true,
            'createdAt': now.subtract(const Duration(minutes: 5)).toIso8601String(),
          },
        ];

        // 1. Initial Home load before refresh: Makkal Kadai's new reel #412 is shown FIRST
        service.updateObservedFeedWatermarks(
          maxFollowedReelId: 412,
          maxFeedReelId: 412,
          items: rankedByPreviousLogic,
        );
        final initialHome = service.prioritizeFreshFollowedForHome(
          rankedByPreviousLogic,
          now: now,
        );
        expect(initialHome.map((e) => e['id']).toList(), ['412', '405', '375']);

        // 2. User pulls to refresh Home: watermark advances to 412 -> reverts to exact previous logic
        service.prepareForHomeRefresh(
          visibleTopReels: initialHome.take(3),
          homeFeedItems: initialHome,
          isHomeRefresh: true,
        );
        final refreshQuery = service.buildFeedQueryParameters(
          limit: 7,
          offset: 0,
          isRefresh: true,
        );
        expect(refreshQuery['followedHomeRefreshed'], 'true');
        expect(refreshQuery['followedWatermarkId'], '412');

        final afterRefreshPreviousLogic = <Map<String, dynamic>>[
          {
            'id': '405',
            'type': 'POST',
            'username': 'Vithusan Convenience',
            'imageUrl': 'https://example.com/405.jpg',
            'isFollowedShop': true,
            'createdAt': now.subtract(const Duration(days: 2)).toIso8601String(),
          },
          {
            'id': '375',
            'type': 'REEL',
            'username': 'kfc',
            'videoUrl': 'https://example.com/375.mp4',
            'isFollowedShop': false,
            'createdAt': now.subtract(const Duration(days: 5)).toIso8601String(),
          },
          {
            'id': '412',
            'type': 'REEL',
            'username': 'Makkal Kadai',
            'videoUrl': 'https://example.com/412.mp4',
            'isFollowedShop': true,
            'createdAt': now.subtract(const Duration(minutes: 5)).toIso8601String(),
          },
        ];
        final homeAfterRefresh = service.prioritizeFreshFollowedForHome(
          afterRefreshPreviousLogic,
          now: now,
        );
        expect(homeAfterRefresh.map((e) => e['id']).toList(), ['405', '375', '412']);

        // 3. Followed shop publishes a brand-new POST #413 (> watermark 412): shows FIRST again!
        final withNewFollowedPost = <Map<String, dynamic>>[
          ...afterRefreshPreviousLogic,
          {
            'id': '413',
            'type': 'POST',
            'username': 'Makkal Kadai',
            'imageUrl': 'https://example.com/413.jpg',
            'isFollowedShop': true,
            'isFreshFollowedPriority': true,
            'createdAt': now.add(const Duration(minutes: 2)).toIso8601String(),
          },
        ];
        final homeWithNewPost = service.prioritizeFreshFollowedForHome(
          withNewFollowedPost,
          now: now.add(const Duration(minutes: 3)),
        );
        expect(homeWithNewPost.first['id'], '413');
        expect(homeWithNewPost.map((e) => e['id']).toList(), ['413', '405', '375', '412']);

        // 4. User refreshes again: #413 acknowledged -> back to exact previous logic
        service.prepareForHomeRefresh(
          visibleTopReels: homeWithNewPost.take(3),
          homeFeedItems: homeWithNewPost,
          isHomeRefresh: true,
        );
        final afterSecondRefresh = service.prioritizeFreshFollowedForHome(
          [
            afterRefreshPreviousLogic[0],
            afterRefreshPreviousLogic[1],
            {
              'id': '413',
              'type': 'POST',
              'username': 'Makkal Kadai',
              'imageUrl': 'https://example.com/413.jpg',
              'isFollowedShop': true,
              'createdAt': now.add(const Duration(minutes: 2)).toIso8601String(),
            },
          ],
          now: now.add(const Duration(minutes: 4)),
        );
        expect(afterSecondRefresh.map((e) => e['id']).toList(), ['405', '375', '413']);
      },
    );
  });
}
