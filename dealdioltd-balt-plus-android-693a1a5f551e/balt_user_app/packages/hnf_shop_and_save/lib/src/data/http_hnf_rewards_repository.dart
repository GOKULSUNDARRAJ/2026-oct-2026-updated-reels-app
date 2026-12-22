import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../models/app_config.dart';
import '../models/brand_models.dart';
import '../models/location_models.dart';
import '../models/voucher_models.dart';
import '../models/wallet_models.dart';
import 'app_presets.dart';
import 'mock_hnf_rewards_repository.dart';

/// Live HTTP repository backed strictly by the HNF `/api/v1` backend.
///
/// When [strictLive] is `true` (default), zero hardcoded brands, balances,
/// cards, ledger rows, favourites, or notifications are returned — failures
/// surface an explicit connection error with retry instead of mock data.
class HttpHnfRewardsRepository extends MockHnfRewardsRepository {
  HttpHnfRewardsRepository({
    this.baseUrl = 'http://127.0.0.1:8790/api/v1',
    this.strictLive = true,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String baseUrl;
  final bool strictLive;
  final http.Client _client;
  String? _accessToken;
  HnfAppKey? _lastAppKey;
  HnfHostSession? _lastSession;
  Future<bool>? _refreshingToken;
  String? lastError;
  final Map<String, String> _serverBrandIdByName = {};

  String? get accessToken => _accessToken;
  bool get isConnectedLive => _accessToken != null;

  /// Silently exchanges host credentials for a fresh customer JWT if the
  /// previous 1-hour access token expired while the app sat idle.
  Future<bool> _refreshAccessToken() async {
    final existing = _refreshingToken;
    if (existing != null) return existing;
    final appKey = _lastAppKey;
    final session = _lastSession;
    if (appKey == null || session == null) return false;
    final fut = () async {
      try {
        final authRes = await _client
            .post(
              Uri.parse('$baseUrl/auth/token-exchange'),
              headers: {'content-type': 'application/json'},
              body: jsonEncode({
                'app_key': appKey.apiKey,
                'external_customer_id': session.externalCustomerId,
                'host_token': session.hostAccessToken,
                'display_name': session.displayName,
                'email': session.maskedEmail.contains('@')
                    ? session.maskedEmail
                    : null,
              }),
            )
            .timeout(const Duration(seconds: 6));
        if (authRes.statusCode == 200) {
          final data = jsonDecode(authRes.body) as Map<String, dynamic>;
          final tok = data['access_token'] as String?;
          if (tok != null && tok.isNotEmpty) {
            _accessToken = tok;
            return true;
          }
        }
      } catch (_) {}
      return false;
    }();
    _refreshingToken = fut;
    try {
      return await fut;
    } finally {
      _refreshingToken = null;
    }
  }

  Future<http.Response> _authedSend(
    Future<http.Response> Function() send,
  ) async {
    final res = await send();
    if (res.statusCode == 401 && await _refreshAccessToken()) {
      return send();
    }
    return res;
  }

  static String _extractError(http.Response res) {
    try {
      final parsed = jsonDecode(res.body);
      if (parsed is Map<String, dynamic>) {
        final detail = parsed['detail']?.toString();
        final title = parsed['title']?.toString();
        if (detail != null && detail.isNotEmpty) return detail;
        if (title != null && title.isNotEmpty) return title;
      }
    } catch (_) {}
    return 'Request failed (HTTP ${res.statusCode}).';
  }

  @override
  Set<String> initialFavouriteIds(HnfAppKey appKey) =>
      strictLive ? <String>{} : super.initialFavouriteIds(appKey);

  @override
  HnfWalletSummary initialWallet(HnfAppKey appKey) => strictLive
      ? const HnfWalletSummary(
          availableCashbackPence: 0,
          pendingCashbackPence: 0,
          customerFundedPence: 0,
          reservedPence: 0,
          restrictedGiftCardPence: 0,
        )
      : super.initialWallet(appKey);

  @override
  List<HnfGiftCard> initialGiftCards(HnfAppKey appKey) =>
      strictLive ? const [] : super.initialGiftCards(appKey);

  @override
  List<HnfLedgerEntry> initialLedger(HnfAppKey appKey) =>
      strictLive ? const [] : super.initialLedger(appKey);

  @override
  List<HnfNotificationItem> initialNotifications(HnfAppKey appKey) =>
      strictLive ? const [] : super.initialNotifications(appKey);

  @override
  Future<HnfAppConfig> connectAndLoadConfig({
    required HnfAppKey appKey,
    required HnfHostSession session,
  }) async {
    _lastAppKey = appKey;
    _lastSession = session;
    final fallback = HnfAppPresets.forApp(appKey);
    try {
      final authRes = await _client
          .post(
            Uri.parse('$baseUrl/auth/token-exchange'),
            headers: {'content-type': 'application/json'},
            body: jsonEncode({
              'app_key': appKey.apiKey,
              'external_customer_id': session.externalCustomerId,
              'host_token': session.hostAccessToken,
              'display_name': session.displayName,
              'email': session.maskedEmail.contains('@')
                  ? session.maskedEmail
                  : null,
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (authRes.statusCode == 200) {
        final data = jsonDecode(authRes.body) as Map<String, dynamic>;
        _accessToken = data['access_token'] as String?;
      } else {
        _accessToken = null;
        if (strictLive) {
          throw StateError(
            'Host authentication failed (HTTP ${authRes.statusCode}) at $baseUrl.',
          );
        }
      }

      final cfgRes = await _client
          .get(
            Uri.parse('$baseUrl/app/config?app_key=${appKey.apiKey}'),
            headers: _authHeaders,
          )
          .timeout(const Duration(seconds: 15));
      if (cfgRes.statusCode == 200) {
        final cfg = jsonDecode(cfgRes.body) as Map<String, dynamic>;
        final primary =
            _parseHex(cfg['primary_color'] as String?) ?? fallback.primaryColor;
        final headlineRaw = cfg['headline'] as String?;
        final subtitle = cfg['subtitle'] as String?;
        final cta = cfg['cta_label'] as String?;
        final version = cfg['version'] ?? 1;
        final hsl = HSLColor.fromColor(primary);

        final flags = cfg['feature_flags'] as Map<String, dynamic>?;
        final features = flags == null
            ? fallback.features
            : HnfFeatureFlags(
                showLocalBusinesses: _boolFlag(
                  flags['show_local_businesses'],
                  fallback.features.showLocalBusinesses,
                ),
                showOnlineOnly: _boolFlag(
                  flags['show_online_only'],
                  fallback.features.showOnlineOnly,
                ),
                enableFavourites: _boolFlag(
                  flags['enable_favourites'],
                  fallback.features.enableFavourites,
                ),
                enableLocation: _boolFlag(
                  flags['enable_location'],
                  fallback.features.enableLocation,
                ),
                enableWalletTopUp: _boolFlag(
                  flags['enable_wallet_topup'],
                  false,
                ),
                enableBankWithdrawal: _boolFlag(
                  flags['enable_bank_withdrawal'],
                  false,
                ),
                enableCouncilTax: _boolFlag(
                  flags['enable_council_tax'],
                  false,
                ),
                enableSubscriptionSavings: _boolFlag(
                  flags['enable_subscription_savings'],
                  fallback.features.enableSubscriptionSavings,
                ),
                enableLoyaltyConversion: _boolFlag(
                  flags['enable_loyalty_conversion'],
                  fallback.features.enableLoyaltyConversion,
                ),
                enableCharityDonation: _boolFlag(
                  flags['enable_charity_donation'],
                  fallback.features.enableCharityDonation,
                ),
                cashbackOnFullFaceValue: _boolFlag(
                  flags['cashback_on_full_face_value'],
                  fallback.features.cashbackOnFullFaceValue,
                ),
              );

        final rawMethods = cfg['enabled_payment_methods'] as List<dynamic>?;
        final methodIds = rawMethods != null && rawMethods.isNotEmpty
            ? rawMethods.map(_normaliseMethodId).toSet().toList()
            : fallback.enabledPaymentMethodIds;

        final split = headlineRaw != null
            ? _splitHeadline(headlineRaw)
            : (
                prefix: fallback.heroBanner.headlinePrefix,
                highlight: fallback.heroBanner.headlineHighlight,
              );

        final displayName = cfg['display_name'] as String?;
        final logoUrl = _resolveHttpUrl(cfg['logo_url'] as String?);
        final bannerUrl = _resolveHttpUrl(cfg['banner_url'] as String?);
        final secondaryColor = _parseHex(cfg['secondary_color'] as String?);
        final accentColor = _parseHex(cfg['accent_color'] as String?);
        final surfaceColor = _parseHex(cfg['background_color'] as String?);
        final textColor = _parseHex(cfg['text_color'] as String?);
        final fontFamily =
            (cfg['font_family'] as String?)?.trim().isNotEmpty == true
                ? (cfg['font_family'] as String).trim()
                : fallback.fontFamily;

        return HnfAppConfig(
          appKey: fallback.appKey,
          configVersion: 'live-v$version',
          primaryColor: primary,
          primaryDarkColor: hsl
              .withLightness((hsl.lightness - 0.14).clamp(0.10, 0.36))
              .toColor(),
          primaryBrightColor: hsl
              .withLightness((hsl.lightness + 0.08).clamp(0.32, 0.62))
              .toColor(),
          fontFamily: fontFamily,
          secondaryColor: secondaryColor,
          accentColor: accentColor,
          surfaceColor: surfaceColor,
          textColor: textColor,
          moduleSubtitle: fallback.moduleSubtitle,
          rewardSummaryLabel: fallback.rewardSummaryLabel,
          cashbackBonusDeltaPct: fallback.cashbackBonusDeltaPct,
          markGlyph: fallback.markGlyph,
          displayNameOverride: displayName,
          networkLogoUrl: logoUrl,
          enabledPaymentMethodIds: methodIds,
          hostTabs: fallback.hostTabs,
          enabledDestinations: fallback.enabledDestinations,
          features: features,
          heroBanner: HnfHeroBannerConfig(
            headlinePrefix: split.prefix,
            headlineHighlight: split.highlight,
            subtitle: subtitle ?? fallback.heroBanner.subtitle,
            ctaLabel: cta ?? fallback.heroBanner.ctaLabel,
            ctaDestination: fallback.heroBanner.ctaDestination,
            assetImage: fallback.heroBanner.assetImage,
            networkImageUrl: bannerUrl,
            badgeIcon: fallback.heroBanner.badgeIcon,
          ),
        );
      }
      if (strictLive) {
        throw StateError(
          'Unable to load app config (HTTP ${cfgRes.statusCode}) from $baseUrl.',
        );
      }
    } catch (e) {
      _accessToken = null;
      if (strictLive) {
        if (e is StateError) rethrow;
        final isLocal =
            baseUrl.contains('127.0.0.1') || baseUrl.contains('localhost');
        throw StateError(
          isLocal
              ? 'Unable to connect to live backend API at $baseUrl. Ensure the server is running (over USB: adb reverse tcp:8790 tcp:8790).'
              : 'Unable to connect to live backend API at $baseUrl. Check your internet connection and tap Retry.',
        );
      }
    }
    return fallback;
  }

  static String _mapCategoryId(String hnfCategory, String name) {
    final s = '$hnfCategory $name'.toLowerCase();
    if (s.contains('grocer') || s.contains('supermarket')) return 'groceries';
    if (s.contains('food') ||
        s.contains('drink') ||
        s.contains('dining') ||
        s.contains('restaurant') ||
        s.contains('cafe') ||
        s.contains('coffee')) {
      return 'dining';
    }
    if (s.contains('fashion') ||
        s.contains('clothing') ||
        s.contains('beauty') ||
        s.contains('sport') ||
        s.contains('jewell')) {
      return 'fashion';
    }
    if (s.contains('travel') ||
        s.contains('transport') ||
        s.contains('hotel') ||
        s.contains('flight')) {
      return 'travel';
    }
    return 'all';
  }

  static String? _localCoverForName(String name) {
    final n = name.toLowerCase();
    if (n.contains('spice kitchen')) return 'assets/images/local_spice_kitchen.jpg';
    if (n.contains('jaffna taste')) return 'assets/images/local_jaffna_taste.jpg';
    if (n.contains('lotus beauty')) return 'assets/images/local_lotus_beauty.jpg';
    if (n.contains('bean & brew')) return 'assets/images/local_bean_brew.jpg';
    return null;
  }

  static String _stripHtml(String? raw) {
    if (raw == null || raw.isEmpty) return '';
    return raw
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static ({double x, double y}) _spreadCoords(int index, {required bool isLocal}) {
    const natCoords = [
      (x: 0.24, y: 0.36),
      (x: 0.72, y: 0.32),
      (x: 0.32, y: 0.62),
      (x: 0.70, y: 0.58),
      (x: 0.50, y: 0.28),
      (x: 0.18, y: 0.50),
      (x: 0.80, y: 0.44),
      (x: 0.52, y: 0.66),
    ];
    const locCoords = [
      (x: 0.40, y: 0.44),
      (x: 0.60, y: 0.46),
      (x: 0.44, y: 0.55),
      (x: 0.58, y: 0.36),
    ];
    final pool = isLocal ? locCoords : natCoords;
    return pool[index % pool.length];
  }

  @override
  Future<List<HnfBrand>> fetchCatalogue(HnfAppConfig config) async {
    if (_accessToken == null) {
      if (strictLive) {
        throw StateError('Not connected to live backend API.');
      }
      return super.fetchCatalogue(config);
    }
    try {
      final res = await _authedSend(
        () => _client
            .get(
              Uri.parse(
                '$baseUrl/catalogue?app_key=${config.appKey.apiKey}&limit=500',
              ),
              headers: _authHeaders,
            )
            .timeout(const Duration(seconds: 15)),
      );
      if (res.statusCode != 200) {
        if (strictLive) {
          throw StateError(
            'Failed to load live catalogue (HTTP ${res.statusCode}).',
          );
        }
        return await super.fetchCatalogue(config);
      }
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final items = (body['items'] as List<dynamic>? ?? const []);
      _serverBrandIdByName.clear();
      final out = <HnfBrand>[];
      var natIdx = 0;
      var locIdx = 0;

      for (final raw in items) {
        if (raw is! Map<String, dynamic>) continue;
        final id = (raw['id'] ?? '').toString().trim();
        final name = (raw['name'] ?? '').toString().trim();
        if (id.isEmpty || name.isEmpty) continue;
        _serverBrandIdByName[name.toLowerCase()] = id;

        final isLocal = raw['kind'] == 'local';
        final source = (raw['source'] ?? (isLocal ? 'local' : 'seeded')).toString();
        final tilloSlug = (raw['tillo_slug'] as String?)?.trim();
        final logoUrl = _resolveHttpUrl(raw['logo_url'] as String?);
        final cardUrl = _resolveHttpUrl(raw['gift_card_url'] as String?);
        final coverUrl = _resolveHttpUrl(raw['cover_url'] as String?);
        final shortTagline = (raw['short_tagline'] as String?)?.trim();
        final latitude = (raw['latitude'] as num?)?.toDouble();
        final longitude = (raw['longitude'] as num?)?.toDouble();
        final cashbackPct = (raw['cashback_pct'] as num?)?.toDouble() ?? 0.0;
        final minPence = (raw['min_pence'] as num?)?.toInt() ?? 500;
        final maxPence = (raw['max_pence'] as num?)?.toInt() ?? 50000;
        final fixedDenoms = (raw['fixed_denominations_pence'] as List<dynamic>? ?? const [])
            .whereType<num>()
            .map((n) => n.toInt())
            .toList();
        final online = raw['online_redemption'] == true || raw['online_redemption'] == 1;
        final instore = raw['instore_redemption'] == true || raw['instore_redemption'] == 1;
        final hnfCategory = (raw['hnf_category'] ?? (isLocal ? 'Local business' : 'Gift Cards')).toString();
        final hnfSub = (raw['hnf_subcategory'] ?? hnfCategory).toString();
        final cleanDesc = _stripHtml(raw['description'] as String?);
        final cleanTerms = _stripHtml(raw['terms'] as String?);
        final address = (raw['address'] as String?)?.trim();
        final hours = (raw['hours'] as String?)?.trim();
        final coords = _spreadCoords(isLocal ? locIdx++ : natIdx++, isLocal: isLocal);
        final words = name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
        final logoKey = name.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');

        out.add(
          HnfBrand(
            id: id,
            name: name,
            kind: isLocal ? HnfBrandKind.local : HnfBrandKind.national,
            categoryId: _mapCategoryId(hnfCategory, name),
            categorySubtitle: isLocal ? hnfCategory : hnfSub,
            hnfCategory: hnfCategory,
            cashbackPct: cashbackPct,
            isUpToRate: !isLocal,
            minPence: minPence,
            maxPence: maxPence,
            fixedDenominationsPence: fixedDenoms,
            onlineRedemption: online,
            instoreRedemption: instore,
            isOpenNow: true,
            distanceMiles: null,
            travelMinutes: null,
            vatType: (raw['vat_type'] ?? 'MPV').toString(),
            approvalRequired: raw['approval_required'] == true || raw['approval_required'] == 1,
            cancelDigitalSupported: raw['cancel_digital'] == true || raw['cancel_digital'] == 1,
            tagline: isLocal
                ? ((shortTagline != null && shortTagline.isNotEmpty)
                    ? shortTagline
                    : (address != null && address.isNotEmpty ? address : hnfCategory))
                : (source == 'tillo_live'
                    ? 'Synced live from Tillo (${tilloSlug ?? id})'
                    : hnfSub),
            description: cleanDesc.isNotEmpty
                ? cleanDesc
                : (isLocal
                    ? 'Local partner voucher redeemable in-store via short-lived signed QR code.'
                    : 'Digital gift card supplied live via Tillo (${tilloSlug ?? id}).'),
            terms: cleanTerms.isNotEmpty
                ? cleanTerms
                : 'Standard $name gift card terms apply. Cashback is credited on full face value after confirmed purchase.',
            isFeatured: isLocal || natIdx <= 12,
            logoKey: isLocal ? null : logoKey,
            networkLogoUrl: logoUrl,
            networkCardUrl: cardUrl,
            source: source,
            tilloSlug: tilloSlug,
            coverAsset: isLocal && coverUrl == null ? _localCoverForName(name) : null,
            networkCoverUrl: isLocal ? coverUrl : null,
            badgeAccent: isLocal ? config.primaryColor : null,
            badgeShortTop: isLocal && words.isNotEmpty ? words.first : null,
            badgeShortBottom: isLocal && words.length > 1 ? words[1] : null,
            rating: null,
            reviewCount: null,
            address: address,
            openingHours: hours,
            latitude: latitude,
            longitude: longitude,
            mapX: coords.x,
            mapY: coords.y,
          ),
        );
      }
      return out;
    } catch (e) {
      if (strictLive) {
        if (e is StateError) rethrow;
        throw StateError('Unable to load live catalogue from $baseUrl.');
      }
      return super.fetchCatalogue(config);
    }
  }

  Future<Set<String>?> fetchFavourites() async {
    if (_accessToken == null) return null;
    try {
      final res = await _authedSend(
        () => _client
            .get(Uri.parse('$baseUrl/favourites'), headers: _authHeaders)
            .timeout(const Duration(seconds: 6)),
      );
      if (res.statusCode != 200) return null;
      final d = jsonDecode(res.body) as Map<String, dynamic>;
      return (d['brand_ids'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toSet();
    } catch (_) {
      return null;
    }
  }

  String resolveServerBrandId(HnfBrand brand) {
    return _serverBrandIdByName[brand.name.toLowerCase().trim()] ?? brand.id;
  }

  Future<({HnfWalletSummary wallet, List<HnfLedgerEntry> entries})?>
      fetchWalletAndLedger() async {
    if (_accessToken == null) return null;
    try {
      final res = await _authedSend(
        () => _client
            .get(Uri.parse('$baseUrl/wallet/ledger'), headers: _authHeaders)
            .timeout(const Duration(seconds: 6)),
      );
      if (res.statusCode != 200) return null;
      final d = jsonDecode(res.body) as Map<String, dynamic>;
      final w = d['wallet'] as Map<String, dynamic>;
      final wallet = HnfWalletSummary(
        availableCashbackPence: (w['available_cashback_pence'] as num?)?.toInt() ?? 0,
        pendingCashbackPence: (w['pending_cashback_pence'] as num?)?.toInt() ?? 0,
        customerFundedPence: (w['customer_funded_pence'] as num?)?.toInt() ?? 0,
        reservedPence: (w['reserved_pence'] as num?)?.toInt() ?? 0,
        restrictedGiftCardPence:
            (w['restricted_gift_card_pence'] as num?)?.toInt() ?? 0,
        subscriptionSavingsPence:
            (w['subscription_savings_pence'] as num?)?.toInt() ?? 0,
        councilTaxSavingsPence:
            (w['council_tax_savings_pence'] as num?)?.toInt() ?? 0,
        retailerRewardsPence:
            (w['retailer_rewards_pence'] as num?)?.toInt() ?? 0,
      );
      final rawEntries = (d['entries'] as List<dynamic>? ?? const []);
      final entries = rawEntries.map((raw) {
        final e = raw as Map<String, dynamic>;
        final amt = (e['amount_pence'] as num?)?.toInt() ?? 0;
        final isCredit = (e['direction'] as String?) == 'credit';
        return HnfLedgerEntry(
          id: e['id'] as String? ?? 'ent',
          journalRef: e['journal_ref'] as String? ?? 'JRN',
          title: e['description'] as String? ?? 'Ledger entry',
          subtitle: e['bucket'] as String? ?? 'wallet',
          amountPence: isCredit ? amt : -amt,
          bucket: _parseBucket(e['bucket'] as String?),
          status: 'Posted (live)',
          createdAt: DateTime.tryParse(e['created_at'] as String? ?? '') ??
              DateTime.now(),
        );
      }).toList();
      return (wallet: wallet, entries: entries);
    } catch (_) {
      return null;
    }
  }

  Future<List<HnfGiftCard>?> fetchGiftCards() async {
    if (_accessToken == null) return null;
    try {
      final res = await _authedSend(
        () => _client
            .get(Uri.parse('$baseUrl/gift-cards'), headers: _authHeaders)
            .timeout(const Duration(seconds: 6)),
      );
      if (res.statusCode != 200) return null;
      final d = jsonDecode(res.body) as Map<String, dynamic>;
      final rows = (d['gift_cards'] as List<dynamic>? ?? const []);
      return rows.map((raw) {
        final c = raw as Map<String, dynamic>;
        final isLocal = (c['is_local'] == 1) || (c['is_local'] == true);
        final brandName = c['brand_name'] as String? ?? 'Gift card';
        final masked = c['masked_code'] as String? ?? '••••';
        final logoKey = brandName.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
        return HnfGiftCard(
          id: c['id'] as String,
          brandId: c['brand_id'] as String? ?? '',
          brandName: brandName,
          logoKey: isLocal ? null : logoKey,
          isLocal: isLocal,
          originalValuePence: (c['original_value_pence'] as num?)?.toInt() ?? 0,
          remainingBalancePence:
              (c['remaining_balance_pence'] as num?)?.toInt() ?? 0,
          maskedCode: masked,
          demoCode: masked,
          demoPin: '••••',
          purchasedAt: DateTime.tryParse(c['created_at'] as String? ?? '') ??
              DateTime.now(),
          expiryLabel: c['expiry_label'] as String? ?? 'See brand terms',
          redemptionInstructions: isLocal
              ? 'Tap "Redeem at merchant" to show a live short-lived signed RDM QR code.'
              : 'Tap "Reveal code" to decrypt your voucher from the HNF backend.',
        );
      }).toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> setFavourite(String brandId, bool isFavourite) async {
    if (_accessToken == null) return;
    try {
      final uri = Uri.parse('$baseUrl/favourites/${Uri.encodeComponent(brandId)}');
      await _authedSend(
        () => (isFavourite
                ? _client.post(uri, headers: _authHeaders)
                : _client.delete(uri, headers: _authHeaders))
            .timeout(const Duration(seconds: 5)),
      );
    } catch (_) {}
  }

  Future<({String code, String pin})?> revealGiftCard(String cardId) async {
    if (_accessToken == null) return null;
    try {
      final res = await _authedSend(
        () => _client
            .post(
              Uri.parse('$baseUrl/gift-cards/${Uri.encodeComponent(cardId)}/reveal'),
              headers: _authHeaders,
            )
            .timeout(const Duration(seconds: 6)),
      );
      if (res.statusCode != 200) return null;
      final d = jsonDecode(res.body) as Map<String, dynamic>;
      return (
        code: d['code'] as String? ?? '',
        pin: d['pin'] as String? ?? '0000',
      );
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> createLiveOrder({
    required HnfBrand brand,
    required int faceValuePence,
    required int requestedWalletPence,
    required String paymentMethodId,
    required String idempotencyKey,
  }) async {
    lastError = null;
    if (_accessToken == null && !await _refreshAccessToken()) {
      lastError = 'Not connected to the live backend API.';
      return null;
    }
    try {
      final serverBrandId = resolveServerBrandId(brand);
      final qBody = jsonEncode({
        'brand_id': serverBrandId,
        'face_value_pence': faceValuePence,
        'requested_wallet_pence': requestedWalletPence,
        'payment_method_id': _normaliseMethodId(paymentMethodId),
        'currency': 'GBP',
      });
      final qRes = await _authedSend(
        () => _client
            .post(
              Uri.parse('$baseUrl/payments/quote'),
              headers: _authHeaders,
              body: qBody,
            )
            .timeout(const Duration(seconds: 8)),
      );
      if (qRes.statusCode != 200) {
        lastError = _extractError(qRes);
        return null;
      }
      final q = jsonDecode(qRes.body) as Map<String, dynamic>;
      final quoteId = q['quote_id'] as String?;
      if (quoteId == null) {
        lastError = 'Invalid quote response from server.';
        return null;
      }

      final cRes = await _authedSend(
        () => _client
            .post(
              Uri.parse('$baseUrl/payments/create'),
              headers: {
                ..._authHeaders,
                'idempotency-key': idempotencyKey,
              },
              body: jsonEncode({'quote_id': quoteId}),
            )
            .timeout(const Duration(seconds: 10)),
      );
      if (cRes.statusCode != 200) {
        lastError = _extractError(cRes);
        return null;
      }
      return jsonDecode(cRes.body) as Map<String, dynamic>;
    } catch (e) {
      lastError = 'Unable to reach live backend ($e).';
      return null;
    }
  }

  /// Dev/sandbox helper (`POST /dev/orders/:id/confirm-sandbox`); blocked in production.
  Future<Map<String, dynamic>?> confirmSandboxOrder(String orderId) async {
    lastError = null;
    if (_accessToken == null && !await _refreshAccessToken()) {
      lastError = 'Not connected to the live backend API.';
      return null;
    }
    try {
      final res = await _authedSend(
        () => _client
            .post(
              Uri.parse(
                '$baseUrl/dev/orders/${Uri.encodeComponent(orderId)}/confirm-sandbox',
              ),
              headers: _authHeaders,
            )
            .timeout(const Duration(seconds: 15)),
      );
      if (res.statusCode != 200) {
        lastError = _extractError(res);
        return null;
      }
      return jsonDecode(res.body) as Map<String, dynamic>;
    } catch (e) {
      lastError = 'Unable to confirm order with live backend ($e).';
      return null;
    }
  }

  /// Requests a short-lived signed `RDM.` redemption token for Merchant Connect / DigiPOS.
  Future<String?> issueRedemptionQr(String cardId, {int ttlSeconds = 120}) async {
    if (_accessToken == null) return null;
    try {
      final res = await _authedSend(
        () => _client
            .post(
              Uri.parse('$baseUrl/gift-cards/${Uri.encodeComponent(cardId)}/qr'),
              headers: _authHeaders,
              body: jsonEncode({'ttl_seconds': ttlSeconds}),
            )
            .timeout(const Duration(seconds: 6)),
      );
      if (res.statusCode != 200) return null;
      final d = jsonDecode(res.body) as Map<String, dynamic>;
      return d['redemption_token'] as String?;
    } catch (_) {
      return null;
    }
  }

  /// Polls pending cashier redemption requests awaiting customer approval.
  Future<List<Map<String, dynamic>>> fetchPendingPayments() async {
    if (_accessToken == null) return const [];
    try {
      final res = await _authedSend(
        () => _client
            .get(
              Uri.parse('$baseUrl/customer/payments/pending'),
              headers: _authHeaders,
            )
            .timeout(const Duration(seconds: 5)),
      );
      if (res.statusCode != 200) return const [];
      final d = jsonDecode(res.body) as Map<String, dynamic>;
      return (d['pending'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>();
    } catch (_) {
      return const [];
    }
  }

  /// Approves or declines a pending merchant redemption request (`POST /customer/payments/authorise`).
  Future<Map<String, dynamic>?> authoriseMerchantPayment(
    String transactionId, {
    required bool approve,
  }) async {
    if (_accessToken == null) return null;
    try {
      final res = await _authedSend(
        () => _client
            .post(
              Uri.parse('$baseUrl/customer/payments/authorise'),
              headers: _authHeaders,
              body: jsonEncode({
                'transaction_id': transactionId,
                'approve': approve,
              }),
            )
            .timeout(const Duration(seconds: 8)),
      );
      if (res.statusCode != 200) return null;
      return jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Map<String, String> get _authHeaders => {
        'content-type': 'application/json',
        if (_accessToken != null) 'authorization': 'Bearer $_accessToken',
      };

  static bool _boolFlag(Object? val, bool fallback) {
    if (val is bool) return val;
    if (val is num) return val != 0;
    return fallback;
  }

  /// `GET /api/v1/locations/autocomplete` (server-side Google Places proxy).
  Future<({bool configured, String source, List<HnfPlaceSuggestion> suggestions})?>
      autocompleteLocations(String query, {String? sessionToken}) async {
    if (!isConnectedLive) return null;
    try {
      final params = <String, String>{'q': query};
      if (sessionToken != null && sessionToken.isNotEmpty) {
        params['session_token'] = sessionToken;
      }
      final uri = Uri.parse('$baseUrl/locations/autocomplete')
          .replace(queryParameters: params);
      final res = await _authedSend(
        () => _client
            .get(uri, headers: _authHeaders)
            .timeout(const Duration(seconds: 6)),
      );
      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final rows = (data['suggestions'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(
            (m) => HnfPlaceSuggestion(
              placeId: (m['place_id'] ?? '').toString(),
              label: (m['label'] ?? '').toString(),
              mainText: (m['main_text'] ?? m['label'] ?? '').toString(),
              secondaryText: (m['secondary_text'] ?? '').toString(),
              lat: (m['lat'] as num?)?.toDouble(),
              lng: (m['lng'] as num?)?.toDouble(),
            ),
          )
          .where((s) => s.placeId.isNotEmpty && s.label.isNotEmpty)
          .toList();
      return (
        configured: data['configured'] == true,
        source: (data['source'] ?? 'fallback').toString(),
        suggestions: rows,
      );
    } catch (_) {
      return null;
    }
  }

  /// `GET /api/v1/locations/place/:placeId`.
  Future<HnfResolvedLocation?> resolvePlace(
    String placeId, {
    String? sessionToken,
  }) async {
    if (!isConnectedLive) return null;
    try {
      final uri = Uri.parse(
        '$baseUrl/locations/place/${Uri.encodeComponent(placeId)}',
      ).replace(
        queryParameters: (sessionToken != null && sessionToken.isNotEmpty)
            ? {'session_token': sessionToken}
            : null,
      );
      final res = await _authedSend(
        () => _client
            .get(uri, headers: _authHeaders)
            .timeout(const Duration(seconds: 6)),
      );
      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final p = data['place'] as Map<String, dynamic>?;
      final lat = (p?['lat'] as num?)?.toDouble();
      final lng = (p?['lng'] as num?)?.toDouble();
      if (p == null || lat == null || lng == null) return null;
      return HnfResolvedLocation(
        label: (p['label'] ?? '').toString(),
        address: (p['address'] ?? '').toString(),
        lat: lat,
        lng: lng,
        source: (data['source'] ?? 'fallback').toString(),
      );
    } catch (_) {
      return null;
    }
  }

  /// `GET /api/v1/locations/reverse`.
  Future<HnfResolvedLocation?> reverseGeocodeLocation(
    double lat,
    double lng,
  ) async {
    if (!isConnectedLive) return null;
    try {
      final uri = Uri.parse('$baseUrl/locations/reverse').replace(
        queryParameters: {
          'lat': lat.toStringAsFixed(6),
          'lng': lng.toStringAsFixed(6),
        },
      );
      final res = await _authedSend(
        () => _client
            .get(uri, headers: _authHeaders)
            .timeout(const Duration(seconds: 6)),
      );
      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final label = (data['label'] ?? '').toString().trim();
      if (label.isEmpty) return null;
      return HnfResolvedLocation(
        label: label,
        address: (data['address'] ?? label).toString(),
        lat: (data['lat'] as num?)?.toDouble() ?? lat,
        lng: (data['lng'] as num?)?.toDouble() ?? lng,
        source: (data['source'] ?? 'fallback').toString(),
      );
    } catch (_) {
      return null;
    }
  }

  /// `POST /api/v1/locations/nearby-branches` (max 12 brands per call).
  Future<({bool configured, String source, Map<String, HnfBranchPin> pins})?>
      fetchNearbyBranchPins({
    required double lat,
    required double lng,
    required double radiusMiles,
    required List<HnfBrand> brands,
  }) async {
    if (!isConnectedLive || brands.isEmpty) return null;
    try {
      final payloadBrands = brands
          .take(12)
          .map(
            (b) => {
              'brand_id': b.id,
              'query': b.isLocal ? '${b.name} ${b.categorySubtitle}' : b.name,
            },
          )
          .toList();
      final res = await _authedSend(
        () => _client
            .post(
              Uri.parse('$baseUrl/locations/nearby-branches'),
              headers: {..._authHeaders, 'content-type': 'application/json'},
              body: jsonEncode({
                'lat': lat,
                'lng': lng,
                'radius_miles': radiusMiles.clamp(0.5, 31.1),
                'brands': payloadBrands,
              }),
            )
            .timeout(const Duration(seconds: 10)),
      );
      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final map = <String, HnfBranchPin>{};
      for (final raw in (data['pins'] as List<dynamic>? ?? const [])) {
        if (raw is! Map<String, dynamic>) continue;
        final brandId = (raw['brand_id'] ?? '').toString();
        final plat = (raw['lat'] as num?)?.toDouble();
        final plng = (raw['lng'] as num?)?.toDouble();
        if (brandId.isEmpty || plat == null || plng == null) continue;
        map[brandId] = HnfBranchPin(
          brandId: brandId,
          placeId: (raw['place_id'] ?? '').toString(),
          name: (raw['name'] ?? '').toString(),
          address: (raw['address'] ?? '').toString(),
          lat: plat,
          lng: plng,
          distanceMiles: (raw['distance_miles'] as num?)?.toDouble() ?? 0.1,
          distanceLabel: (raw['distance_label'] ?? '').toString(),
        );
      }
      return (
        configured: data['configured'] == true,
        source: (data['source'] ?? 'fallback').toString(),
        pins: map,
      );
    } catch (_) {
      return null;
    }
  }

  static String _normaliseMethodId(Object? raw) {
    final s = raw.toString().toLowerCase().trim();
    if (s.contains('apple')) return 'apple_pay';
    if (s.contains('google')) return 'google_pay';
    if (s.contains('bank') || s.contains('payit')) return 'pay_by_bank';
    return 'card';
  }

  static HnfLedgerBucket _parseBucket(String? bucket) {
    return switch (bucket) {
      'available_cashback' => HnfLedgerBucket.availableCashback,
      'pending_cashback' => HnfLedgerBucket.pendingCashback,
      'customer_funded_principal' => HnfLedgerBucket.customerFunded,
      'reserved_funds' => HnfLedgerBucket.reserved,
      'subscription_savings' => HnfLedgerBucket.subscriptionSavings,
      'council_tax_savings' => HnfLedgerBucket.councilTaxSavings,
      'retailer_rewards' => HnfLedgerBucket.retailerRewards,
      _ => HnfLedgerBucket.restrictedGiftCard,
    };
  }

  /// `GET /api/v1/wallet/overview` — unified app-scoped wallet overview for UC01–UC05.
  Future<({HnfWalletSummary wallet, HnfWalletOverview overview})?>
      fetchWalletOverview() async {
    if (_accessToken == null) return null;
    try {
      final res = await _authedSend(
        () => _client
            .get(Uri.parse('$baseUrl/wallet/overview'), headers: _authHeaders)
            .timeout(const Duration(seconds: 8)),
      );
      if (res.statusCode != 200) return null;
      final d = jsonDecode(res.body) as Map<String, dynamic>;
      final w = (d['wallet'] as Map<String, dynamic>? ?? const {});
      final wallet = HnfWalletSummary(
        availableCashbackPence: (w['available_cashback_pence'] as num?)?.toInt() ?? 0,
        pendingCashbackPence: (w['pending_cashback_pence'] as num?)?.toInt() ?? 0,
        customerFundedPence: (w['customer_funded_pence'] as num?)?.toInt() ?? 0,
        reservedPence: (w['reserved_pence'] as num?)?.toInt() ?? 0,
        restrictedGiftCardPence: (w['restricted_gift_card_pence'] as num?)?.toInt() ?? 0,
        subscriptionSavingsPence: (w['subscription_savings_pence'] as num?)?.toInt() ?? 0,
        councilTaxSavingsPence: (w['council_tax_savings_pence'] as num?)?.toInt() ?? 0,
        retailerRewardsPence: (w['retailer_rewards_pence'] as num?)?.toInt() ?? 0,
      );

      final pref = (d['preference'] as Map<String, dynamic>? ?? const {});
      final sub = (d['subscription'] as Map<String, dynamic>? ?? const {});
      final subLink = sub['link'] as Map<String, dynamic>?;
      final subM = (sub['metrics'] as Map<String, dynamic>? ?? const {});
      final cnc = (d['council'] as Map<String, dynamic>? ?? const {});
      final cncAcc = cnc['account'] as Map<String, dynamic>?;
      final cncM = (cnc['metrics'] as Map<String, dynamic>? ?? const {});
      final ch = (d['charity'] as Map<String, dynamic>? ?? const {});
      final chSel = ch['selected_charity'] as Map<String, dynamic>?;
      final chT = (ch['totals'] as Map<String, dynamic>? ?? const {});
      final ret = (d['retailer'] as Map<String, dynamic>? ?? const {});

      final overview = HnfWalletOverview(
        destination: HnfCashbackDestination.fromApi(pref['destination'] as String?),
        destinationId: pref['destination_id'] as String?,
        destinationLabel: (pref['destination_label'] ?? 'Normal Wallet').toString(),
        consentVersion: (pref['consent_version'] as num?)?.toInt() ?? 0,
        subscription: HnfSubscriptionOverview(
          linked: sub['linked'] == true,
          subscriberId: subLink?['subscriber_id'] as String?,
          boxId: subLink?['box_id'] as String?,
          mobileNumber: subLink?['mobile_number'] as String?,
          planName: (subLink?['plan_name'] ?? 'Annual Plan (12 months)').toString(),
          currentExpiryDate: subLink?['current_expiry_date'] as String?,
          annualPricePence: (subM['annual_price_pence'] as num?)?.toInt() ?? 10000,
          extraMonthPricePence: (subM['extra_month_price_pence'] as num?)?.toInt() ?? 1000,
          savingsPence: (subM['savings_pence'] as num?)?.toInt() ?? 0,
          remainingAnnualCostPence: (subM['remaining_annual_cost_pence'] as num?)?.toInt() ?? 10000,
          annualRenewedThisCycle: subM['annual_renewed_this_cycle'] == true,
          projectedExtraMonths: (subM['projected_extra_months'] as num?)?.toInt() ?? 0,
          confirmedExtraMonths: (subM['confirmed_extra_months'] as num?)?.toInt() ?? 0,
          canApplyAnnualRenewal: subM['can_apply_annual_renewal'] == true,
          canApplyExtraMonths: subM['can_apply_extra_months'] == true,
          pendingCashbackPence: (sub['pending_cashback_pence'] as num?)?.toInt() ?? 0,
          graph: (sub['graph'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(HnfGraphPoint.fromJson)
              .toList(),
          events: (sub['events'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(HnfSubscriptionEventItem.fromJson)
              .toList(),
        ),
        council: HnfCouncilOverview(
          configured: cnc['configured'] == true,
          councilName: (cncAcc?['council_name'] ?? 'London Borough of Hillingdon').toString(),
          mode: (cncAcc?['mode'] ?? 'manual').toString(),
          accountReference: cncAcc?['account_reference'] as String?,
          monthlyTargetPence: (cncM['monthly_target_pence'] as num?)?.toInt() ?? 0,
          dueDayOfMonth: (cncAcc?['due_day_of_month'] as num?)?.toInt() ?? 1,
          savingsPence: (cncM['council_tax_savings_pence'] as num?)?.toInt() ?? 0,
          reservedForCyclePence: (cncM['reserved_for_cycle_pence'] as num?)?.toInt() ?? 0,
          confirmedAppliedPence: (cncM['confirmed_applied_for_cycle_pence'] as num?)?.toInt() ?? 0,
          selfReportedForCyclePence: (cncM['self_reported_for_cycle_pence'] as num?)?.toInt() ?? 0,
          fundingGapPence: (cncM['funding_gap_pence'] as num?)?.toInt() ?? 0,
          targetSourceLabel: (cncM['target_source_label'] ?? 'Self-entered target').toString(),
          billPaidVerified: cncM['bill_paid_verified'] == true,
          pendingCashbackPence: (cnc['pending_cashback_pence'] as num?)?.toInt() ?? 0,
          graph: (cnc['graph'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(HnfGraphPoint.fromJson)
              .toList(),
          records: (cnc['records'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(HnfCouncilRecordItem.fromJson)
              .toList(),
        ),
        charity: HnfCharityOverview(
          optedIn: ch['opted_in'] == true,
          selectedCharity: chSel != null ? HnfCharityItem.fromJson(chSel) : null,
          activeDirectoryCount: (ch['active_directory_count'] as num?)?.toInt() ?? 0,
          committedPence: (chT['committed_pence'] as num?)?.toInt() ?? 0,
          awaitingPayoutPence: (chT['awaiting_payout_pence'] as num?)?.toInt() ?? 0,
          paidPence: (chT['paid_pence'] as num?)?.toInt() ?? 0,
          pendingPence: (chT['pending_pence'] as num?)?.toInt() ?? 0,
          donations: (ch['donations'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(HnfCharityDonationItem.fromJson)
              .toList(),
        ),
        retailer: HnfRetailerOverview(
          optedIn: ret['opted_in'] == true,
          merchantId: ret['merchant_id'] as String?,
          merchantName: (ret['merchant_name'] ?? 'Honey & Ghee').toString(),
          retailerRewardsPence: (ret['retailer_rewards_pence'] as num?)?.toInt() ?? 0,
          pendingCashbackPence: (ret['pending_cashback_pence'] as num?)?.toInt() ?? 0,
          pendingRequests: (ret['pending_requests'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(HnfRetailerRedemptionItem.fromJson)
              .toList(),
          history: (ret['history'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(HnfRetailerRedemptionItem.fromJson)
              .toList(),
        ),
      );
      return (wallet: wallet, overview: overview);
    } catch (_) {
      return null;
    }
  }

  Future<({bool ok, String? error, Map<String, dynamic>? data})> _jsonCall(
    String method,
    String path, {
    Map<String, dynamic>? body,
    String? idempotencyKey,
  }) async {
    if (_accessToken == null) {
      return (ok: false, error: 'Not connected to live backend API.', data: null);
    }
    try {
      final uri = Uri.parse('$baseUrl$path');
      final encoded = body != null ? jsonEncode(body) : null;
      final res = await _authedSend(() {
        final headers = {
          ..._authHeaders,
          if (idempotencyKey != null) 'idempotency-key': idempotencyKey,
        };
        return (switch (method) {
          'PUT' => _client.put(uri, headers: headers, body: encoded),
          'POST' => _client.post(uri, headers: headers, body: encoded),
          _ => _client.get(uri, headers: headers),
        })
            .timeout(const Duration(seconds: 10));
      });
      final parsed = res.body.isNotEmpty
          ? jsonDecode(res.body) as Map<String, dynamic>
          : <String, dynamic>{};
      if (res.statusCode >= 200 && res.statusCode < 300) {
        return (ok: true, error: null, data: parsed);
      }
      final err = (parsed['detail'] ?? parsed['title'] ?? 'HTTP ${res.statusCode}').toString();
      return (ok: false, error: err, data: parsed);
    } catch (e) {
      return (ok: false, error: e.toString(), data: null);
    }
  }

  Future<({bool ok, String? error, Map<String, dynamic>? data})> updateCashbackPreference({
    required HnfCashbackDestination destination,
    String? destinationId,
    required bool consentAccepted,
  }) =>
      _jsonCall(
        'PUT',
        '/wallet/preference',
        body: {
          'destination': destination.apiValue,
          if (destinationId != null) 'destination_id': destinationId,
          'consent_accepted': consentAccepted,
        },
      );

  Future<({bool ok, String? error, Map<String, dynamic>? data})> transferWalletBucket({
    required String fromBucket,
    required String toBucket,
    required int amountPence,
    String? note,
  }) =>
      _jsonCall(
        'POST',
        '/wallet/transfers',
        idempotencyKey: 'tr-${DateTime.now().millisecondsSinceEpoch}',
        body: {
          'from_bucket': fromBucket,
          'to_bucket': toBucket,
          'amount_pence': amountPence,
          if (note != null && note.isNotEmpty) 'note': note,
        },
      );

  Future<({bool ok, String? error, Map<String, dynamic>? data})> lookupSubscription(
    String mobileNumber,
  ) =>
      _jsonCall('POST', '/subscriptions/lookup', body: {'mobile_number': mobileNumber});

  Future<({bool ok, String? error, Map<String, dynamic>? data})> verifySubscriptionOtp(
    String challengeId,
    String otpCode,
  ) =>
      _jsonCall(
        'POST',
        '/subscriptions/verify',
        body: {'challenge_id': challengeId, 'otp_code': otpCode},
      );

  Future<({bool ok, String? error, Map<String, dynamic>? data})> linkSubscription({
    required String challengeId,
    required String otpCode,
    required bool optInCashback,
  }) =>
      _jsonCall(
        'POST',
        '/subscriptions/link',
        body: {
          'challenge_id': challengeId,
          'otp_code': otpCode,
          'opt_in_cashback': optInCashback,
        },
      );

  Future<({bool ok, String? error, Map<String, dynamic>? data})> applySubscriptionRenewal() =>
      _jsonCall(
        'POST',
        '/subscriptions/renew',
        idempotencyKey: 'ren-${DateTime.now().millisecondsSinceEpoch}',
        body: const {},
      );

  Future<({bool ok, String? error, Map<String, dynamic>? data})> applySubscriptionExtraMonths(
    int months,
  ) =>
      _jsonCall(
        'POST',
        '/subscriptions/extend',
        idempotencyKey: 'ext-${DateTime.now().millisecondsSinceEpoch}',
        body: {'months': months},
      );

  /// `POST /api/v1/subscriptions/app-auto-renew` — debits whole monthly units
  /// (e.g. £2.00 / month for Red Cherry Deal Swipes Pass) from customer cashback.
  Future<({bool ok, bool notSupported, String? error, Map<String, dynamic>? data})>
      applyAppSubscriptionAutoRenew({
    int months = 1,
    int unitPricePence = 200,
    String planName = 'Deal Swipes Pass',
    String? idempotencyKey,
  }) async {
    if (_accessToken == null) {
      return (
        ok: false,
        notSupported: false,
        error: 'Not connected to live backend API.',
        data: null,
      );
    }
    try {
      final uri = Uri.parse('$baseUrl/subscriptions/app-auto-renew');
      final encoded = jsonEncode({
        'months': months,
        'unit_price_pence': unitPricePence,
        'plan_name': planName,
      });
      final idem = idempotencyKey ?? 'sra-${DateTime.now().millisecondsSinceEpoch}';
      final res = await _authedSend(() {
        return _client
            .post(
              uri,
              headers: {..._authHeaders, 'idempotency-key': idem},
              body: encoded,
            )
            .timeout(const Duration(seconds: 10));
      });
      if (res.statusCode == 404 || res.statusCode == 405) {
        return (ok: false, notSupported: true, error: 'Endpoint unavailable', data: null);
      }
      final parsed = res.body.isNotEmpty
          ? jsonDecode(res.body) as Map<String, dynamic>
          : <String, dynamic>{};
      if (res.statusCode >= 200 && res.statusCode < 300) {
        return (ok: true, notSupported: false, error: null, data: parsed);
      }
      final err = (parsed['detail'] ?? parsed['title'] ?? 'HTTP ${res.statusCode}').toString();
      return (ok: false, notSupported: false, error: err, data: parsed);
    } catch (e) {
      return (ok: false, notSupported: false, error: e.toString(), data: null);
    }
  }

  Future<({bool ok, String? error, Map<String, dynamic>? data})> setupCouncilAccount({
    required String councilName,
    String? accountReference,
    required int monthlyTargetPence,
    required int dueDayOfMonth,
    required bool optInCashback,
  }) =>
      _jsonCall(
        'POST',
        '/council/setup',
        body: {
          'mode': 'manual',
          'council_name': councilName,
          if (accountReference != null && accountReference.isNotEmpty)
            'account_reference': accountReference,
          'monthly_target_pence': monthlyTargetPence,
          'due_day_of_month': dueDayOfMonth,
          'opt_in_cashback': optInCashback,
        },
      );

  Future<({bool ok, String? error, Map<String, dynamic>? data})> recordCouncilManualPayment({
    required int amountPence,
    required String paymentDate,
    String? reference,
  }) =>
      _jsonCall(
        'POST',
        '/council/manual-record',
        body: {
          'amount_pence': amountPence,
          'payment_date': paymentDate,
          if (reference != null && reference.isNotEmpty) 'reference': reference,
        },
      );

  Future<List<HnfCharityItem>> fetchActiveCharities({String query = ''}) async {
    try {
      final uri = Uri.parse('$baseUrl/charities').replace(
        queryParameters: query.trim().isNotEmpty ? {'q': query.trim()} : null,
      );
      final res = await _client
          .get(uri, headers: _authHeaders)
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return const [];
      final d = jsonDecode(res.body) as Map<String, dynamic>;
      return (d['charities'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(HnfCharityItem.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<({bool ok, String? error, Map<String, dynamic>? data})> issueMemberQrToken({
    String? merchantId,
    int ttlSeconds = 90,
  }) =>
      _jsonCall(
        'POST',
        '/wallet/member-token',
        body: {
          if (merchantId != null && merchantId.isNotEmpty) 'merchant_id': merchantId,
          'ttl_seconds': ttlSeconds,
        },
      );

  Future<({bool ok, String? error, Map<String, dynamic>? data})> authoriseRetailerRedemption({
    required String redemptionId,
    required bool approve,
    int? redeemAmountPence,
  }) =>
      _jsonCall(
        'POST',
        '/customer/retailer-redemptions/authorise',
        body: {
          'redemption_id': redemptionId,
          'approve': approve,
          if (redeemAmountPence != null)
            'redeem_amount_pence': redeemAmountPence,
        },
      );

  /// `GET /api/v1/notifications` — live cashback credited & voucher issued notifications.
  Future<List<HnfNotificationItem>?> fetchNotifications() async {
    if (_accessToken == null) return null;
    try {
      final res = await _authedSend(
        () => _client
            .get(Uri.parse('$baseUrl/notifications'), headers: _authHeaders)
            .timeout(const Duration(seconds: 6)),
      );
      if (res.statusCode != 200) return null;
      final d = jsonDecode(res.body) as Map<String, dynamic>;
      final rows = (d['notifications'] as List<dynamic>? ?? const []);
      return rows.whereType<Map<String, dynamic>>().map((n) {
        final created = DateTime.tryParse((n['created_at'] ?? '').toString());
        return HnfNotificationItem(
          id: (n['id'] ?? '').toString(),
          title: (n['title'] ?? 'Notification').toString(),
          body: (n['body'] ?? '').toString(),
          timeAgo: _formatTimeAgo(created),
          isUnread: n['is_unread'] == true || n['is_unread'] == 1,
        );
      }).toList();
    } catch (_) {
      return null;
    }
  }

  /// `POST /api/v1/notifications/read-all`.
  Future<void> markAllNotificationsRead() async {
    if (_accessToken == null) return;
    try {
      await _authedSend(
        () => _client
            .post(
              Uri.parse('$baseUrl/notifications/read-all'),
              headers: _authHeaders,
            )
            .timeout(const Duration(seconds: 5)),
      );
    } catch (_) {
      // Ignore transient mark-read failure.
    }
  }

  static String _formatTimeAgo(DateTime? dt) {
    if (dt == null) return 'Just now';
    final diff = DateTime.now().difference(dt.toLocal());
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  static ({String prefix, String highlight}) _splitHeadline(String raw) {
    final trimmed = raw.trim();
    final m = RegExp(r'^(.*?)(\s+(?:[A-Z0-9%]+(?:\s+[A-Z0-9%]+){0,2}!))$')
        .firstMatch(trimmed);
    if (m != null) {
      return (prefix: '${m.group(1)} ', highlight: m.group(2)!.trim());
    }
    return (prefix: trimmed, highlight: '');
  }

  String? _resolveHttpUrl(String? raw) {
    final s = raw?.trim();
    if (s == null || s.isEmpty) return null;
    final origin = Uri.tryParse(baseUrl)?.origin;
    if (s.startsWith('http://') || s.startsWith('https://')) {
      final parsed = Uri.tryParse(s);
      if (parsed != null &&
          (parsed.host == '127.0.0.1' || parsed.host == 'localhost') &&
          origin != null &&
          origin.isNotEmpty &&
          !origin.contains('127.0.0.1') &&
          !origin.contains('localhost')) {
        return '$origin${parsed.path}${parsed.hasQuery ? '?${parsed.query}' : ''}';
      }
      return s;
    }
    if (s.startsWith('/')) {
      if (origin != null && origin.isNotEmpty) return '$origin$s';
    }
    return null;
  }

  static Color? _parseHex(String? hex) {
    if (hex == null) return null;
    final clean = hex.replaceAll('#', '').trim();
    if (clean.length != 6) return null;
    final v = int.tryParse(clean, radix: 16);
    if (v == null) return null;
    return Color(0xFF000000 | v);
  }
}
