import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../mydd_auth_service.dart';

/// Central reactive store & MyDD sync service for Saved Store Deals
/// (deals bookmarked/favourited via `ProductDetailScreen` or MyDD Deals feeds).
class SavedDealsService {
  static const String _prefsDealsKey = 'saved_store_deals_v1';
  static const String _prefsFavIdsKey = 'my_deals_favourite_ids_v1';

  static final ValueNotifier<int> versionNotifier = ValueNotifier<int>(0);
  static int savedDealsCountSync = 0;
  static bool _hasPrefetched = false;

  static void clearSessionCache() {
    savedDealsCountSync = 0;
    _hasPrefetched = false;
    versionNotifier.value++;
  }

  static String cleanDealId(dynamic raw) {
    return (raw ?? '')
        .toString()
        .replaceFirst(RegExp(r'^(dd_|reel_|makkal_deal_)'), '')
        .trim();
  }

  static String extractDealId(Map<String, dynamic> deal) {
    final id = cleanDealId(deal['productId'] ?? deal['dealId'] ?? deal['id']);
    if (id.isNotEmpty) return id;
    final name = decodeHtml(
      (deal['dealName'] ?? deal['productName'] ?? deal['title'] ?? '').toString(),
    ).toLowerCase();
    final shop = decodeHtml(
      (deal['agentName'] ?? deal['productAgentName'] ?? deal['shopName'] ?? '').toString(),
    ).toLowerCase();
    return name.isNotEmpty ? '${name}_$shop' : '';
  }

  static String decodeHtml(String raw) {
    return raw
        .replaceAll(RegExp(r'&pound;', caseSensitive: false), '£')
        .replaceAll(RegExp(r'&euro;', caseSensitive: false), '€')
        .replaceAll(RegExp(r'&amp;', caseSensitive: false), '&')
        .replaceAll(RegExp(r'&rsquo;|&#39;|&apos;|&lsquo;', caseSensitive: false), "'")
        .replaceAll(RegExp(r'&quot;', caseSensitive: false), '"')
        .replaceAll(RegExp(r'&nbsp;', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static Map<String, dynamic> normalizeDeal(
    Map<String, dynamic> raw, {
    String? shopName,
    String? shopLogo,
    String? shopAddress,
    String? shopId,
  }) {
    final Map<String, dynamic> normalized = Map<String, dynamic>.from(raw);
    final id = extractDealId(normalized);
    if (id.isNotEmpty) {
      normalized['dealId'] = id;
      normalized['productId'] = id;
    }

    final rawName = (normalized['dealName'] ??
            normalized['productName'] ??
            normalized['dealTitle'] ??
            normalized['title'] ??
            'Special Offer')
        .toString();
    normalized['dealName'] = decodeHtml(rawName);

    final rawDesc = (normalized['dealDescription'] ??
            normalized['productDescription'] ??
            normalized['description'] ??
            normalized['offerType'] ??
            '')
        .toString();
    if (rawDesc.isNotEmpty) {
      normalized['dealDescription'] = decodeHtml(rawDesc);
    }

    final rawImg = (normalized['dealImage'] ??
            normalized['productImage'] ??
            normalized['image'] ??
            '')
        .toString()
        .trim();
    if (rawImg.isNotEmpty && !rawImg.contains('empty_deal')) {
      normalized['dealImage'] = rawImg;
    }

    final resolvedShop = (normalized['agentName'] ??
            normalized['productAgentName'] ??
            normalized['shopName'] ??
            shopName ??
            '')
        .toString()
        .trim();
    if (resolvedShop.isNotEmpty) {
      normalized['agentName'] = decodeHtml(resolvedShop);
      normalized['shopName'] = decodeHtml(resolvedShop);
    }

    final resolvedAddr = (normalized['agentAddress'] ??
            normalized['productAgentAddress'] ??
            normalized['shopAddress'] ??
            shopAddress ??
            '')
        .toString()
        .trim();
    if (resolvedAddr.isNotEmpty) {
      normalized['agentAddress'] = decodeHtml(resolvedAddr);
      normalized['shopAddress'] = decodeHtml(resolvedAddr);
    }

    final resolvedLogo = (normalized['agentImage'] ??
            normalized['productAgentImage'] ??
            normalized['shopLogo'] ??
            shopLogo ??
            '')
        .toString()
        .trim();
    if (resolvedLogo.isNotEmpty) {
      normalized['shopLogo'] = resolvedLogo;
    }

    final resolvedAgentId = (normalized['agentId'] ??
            normalized['productAgentId'] ??
            normalized['shopId'] ??
            shopId ??
            '')
        .toString()
        .trim();
    if (resolvedAgentId.isNotEmpty) {
      normalized['agentId'] = resolvedAgentId;
    }

    final cur = decodeHtml((normalized['productCurrency'] ?? normalized['currency'] ?? '£').toString());
    normalized['productCurrency'] = cur.isNotEmpty ? cur : '£';
    normalized['isFavourite'] = true;
    normalized['dealFavourite'] = 1;
    normalized['productFavourite'] = 1;
    normalized['savedAt'] = normalized['savedAt'] ?? DateTime.now().toIso8601String();
    return normalized;
  }

  /// Loads cached local saved deals count & triggers a one-time silent MyDD API sync.
  static void prefetchCount({bool forceRefresh = false}) {
    if (_hasPrefetched && !forceRefresh) return;
    _hasPrefetched = true;
    loadSavedDeals(syncWithMyddApi: true).catchError((_) => <Map<String, dynamic>>[]);
  }

  static Future<List<Map<String, dynamic>>> _readLocalDeals(SharedPreferences prefs) async {
    final raw = prefs.getString(_prefsDealsKey);
    if (raw == null || raw.trim().isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  static Future<void> _writeLocalDeals(
    SharedPreferences prefs,
    List<Map<String, dynamic>> deals,
  ) async {
    await prefs.setString(_prefsDealsKey, jsonEncode(deals));
    final ids = deals
        .map(extractDealId)
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    await prefs.setStringList(_prefsFavIdsKey, ids);
    savedDealsCountSync = deals.length;
    versionNotifier.value++;
  }

  /// Persists a saved deal snapshot locally and notifies listeners immediately.
  static Future<void> saveDeal(
    Map<String, dynamic> deal, {
    String? shopName,
    String? shopLogo,
    String? shopAddress,
    String? shopId,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final normalized = normalizeDeal(
        deal,
        shopName: shopName,
        shopLogo: shopLogo,
        shopAddress: shopAddress,
        shopId: shopId,
      );
      final key = extractDealId(normalized);
      if (key.isEmpty) return;

      final existing = await _readLocalDeals(prefs);
      existing.removeWhere((item) => extractDealId(item) == key);
      existing.insert(0, normalized);
      await _writeLocalDeals(prefs, existing);
    } catch (e) {
      debugPrint('[SavedDealsService] saveDeal error: $e');
    }
  }

  /// Removes a saved deal locally and notifies listeners immediately.
  static Future<void> removeDeal(String rawDealId) async {
    try {
      final key = cleanDealId(rawDealId);
      if (key.isEmpty) return;
      final prefs = await SharedPreferences.getInstance();
      final existing = await _readLocalDeals(prefs);
      existing.removeWhere((item) => extractDealId(item) == key);
      await _writeLocalDeals(prefs, existing);
    } catch (e) {
      debugPrint('[SavedDealsService] removeDeal error: $e');
    }
  }

  /// Checks whether a deal ID is currently saved locally.
  static Future<bool> isDealSaved(String rawDealId) async {
    final key = cleanDealId(rawDealId);
    if (key.isEmpty) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final favIds = prefs.getStringList(_prefsFavIdsKey) ?? [];
      if (favIds.contains(key)) return true;
      final local = await _readLocalDeals(prefs);
      return local.any((d) => extractDealId(d) == key);
    } catch (_) {
      return false;
    }
  }

  /// Loads saved deals from local storage and optionally reconciles with live MyDD `secure/getMyFavouriteDeals`.
  static Future<List<Map<String, dynamic>>> loadSavedDeals({
    bool syncWithMyddApi = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final localDeals = await _readLocalDeals(prefs);
    final Map<String, Map<String, dynamic>> byId = {};

    for (final d in localDeals) {
      final key = extractDealId(d);
      if (key.isNotEmpty) {
        byId[key] = d;
      }
    }

    if (syncWithMyddApi) {
      try {
        final savedLat = prefs.getDouble('smart_reels_user_lat');
        final savedLng = prefs.getDouble('smart_reels_user_lng');
        final apiFavs = await MyDDAuthService.fetchMyFavouriteDeals(
          latitude: (savedLat != null && savedLat != 0) ? savedLat.toString() : '51.5074',
          longitude: (savedLng != null && savedLng != 0) ? savedLng.toString() : '-0.1278',
          count: 50,
        );

        if (apiFavs.isNotEmpty) {
          final Map<String, Map<String, dynamic>> merged = {};
          // 1. Live MyDD favourites first (authoritative server data)
          for (final rawApi in apiFavs) {
            final norm = normalizeDeal(rawApi);
            final key = extractDealId(norm);
            if (key.isEmpty) continue;
            final prev = byId[key];
            if (prev != null) {
              // Preserve local store metadata if API omitted any field
              if ((norm['shopLogo'] ?? '').toString().isEmpty && (prev['shopLogo'] ?? '').toString().isNotEmpty) {
                norm['shopLogo'] = prev['shopLogo'];
              }
              if ((norm['agentAddress'] ?? '').toString().isEmpty && (prev['agentAddress'] ?? '').toString().isNotEmpty) {
                norm['agentAddress'] = prev['agentAddress'];
                norm['shopAddress'] = prev['agentAddress'];
              }
              if ((norm['agentName'] ?? '').toString().isEmpty && (prev['agentName'] ?? '').toString().isNotEmpty) {
                norm['agentName'] = prev['agentName'];
                norm['shopName'] = prev['agentName'];
              }
            }
            merged[key] = norm;
          }
          // 2. Keep any locally saved deals that are still marked favourite locally
          final favIds = (prefs.getStringList(_prefsFavIdsKey) ?? []).toSet();
          for (final entry in byId.entries) {
            if (!merged.containsKey(entry.key) && favIds.contains(entry.key)) {
              merged[entry.key] = entry.value;
            }
          }
          final mergedList = merged.values.toList();
          await _writeLocalDeals(prefs, mergedList);
          return mergedList;
        }
      } catch (e) {
        debugPrint('[SavedDealsService] MyDD sync warning: $e');
      }
    }

    final list = byId.values.toList();
    if (savedDealsCountSync != list.length) {
      savedDealsCountSync = list.length;
      versionNotifier.value++;
    }
    return list;
  }
}
