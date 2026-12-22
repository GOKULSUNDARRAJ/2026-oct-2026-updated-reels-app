import '../models/app_config.dart';
import '../models/brand_models.dart';
import '../models/checkout_models.dart';
import '../models/voucher_models.dart';
import '../models/wallet_models.dart';

/// Backend adapter contract mirroring the HNF `/api/v1` specification.
///
/// Swap [MockHnfRewardsRepository] for an authenticated HTTP implementation
/// without touching any UI screens or widgets.
abstract class HnfRewardsRepository {
  /// `POST /api/v1/auth/token-exchange` + `GET /api/v1/app/config`.
  Future<HnfAppConfig> connectAndLoadConfig({
    required HnfAppKey appKey,
    required HnfHostSession session,
  });

  /// `GET /api/v1/catalogue` (merged featured + 334 Tillo GBP seed + local).
  Future<List<HnfBrand>> fetchCatalogue(HnfAppConfig config);

  /// `GET /api/v1/payment-methods`.
  List<HnfPaymentMethod> getPaymentMethods(HnfAppConfig config);

  /// Initial demo favourites for an app (production: `GET /api/v1/favourites`).
  Set<String> initialFavouriteIds(HnfAppKey appKey);

  /// Initial wallet summary separated across all 5 ledger buckets.
  HnfWalletSummary initialWallet(HnfAppKey appKey);

  /// Initial issued vouchers (`GET /api/v1/gift-cards`).
  List<HnfGiftCard> initialGiftCards(HnfAppKey appKey);

  /// Initial immutable ledger entries (`GET /api/v1/wallet/ledger`).
  List<HnfLedgerEntry> initialLedger(HnfAppKey appKey);

  /// Initial notifications (`GET /api/v1/notifications`).
  List<HnfNotificationItem> initialNotifications(HnfAppKey appKey);

  /// `POST /api/v1/payments/quote`.
  HnfCheckoutQuote createQuote({
    required HnfAppConfig config,
    required HnfBrand brand,
    required int faceValuePence,
    required HnfWalletSummary wallet,
    required int requestedWalletPence,
    required String paymentMethodId,
  });
}
