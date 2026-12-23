import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../api_config.dart';

class OfferTypeConfigItem {
  final String id;
  final String baseType;
  final String label;
  final String iconKey;
  final bool enabled;

  const OfferTypeConfigItem({
    required this.id,
    required this.baseType,
    required this.label,
    required this.iconKey,
    required this.enabled,
  });

  factory OfferTypeConfigItem.fromJson(Map<String, dynamic> json) {
    final baseType = (json['baseType'] ?? 'Flat off').toString().trim();
    final label = (json['label'] ?? baseType).toString().trim();
    return OfferTypeConfigItem(
      id: (json['id'] ?? label).toString().trim(),
      baseType: baseType.isNotEmpty ? baseType : 'Flat off',
      label: label.isNotEmpty ? label : baseType,
      iconKey: (json['icon'] ?? 'local_offer').toString().trim(),
      enabled: json['enabled'] != false,
    );
  }
}

class ChannelConfigItem {
  final String id;
  final String label;
  final String iconKey;
  final bool enabled;

  const ChannelConfigItem({
    required this.id,
    required this.label,
    required this.iconKey,
    required this.enabled,
  });

  factory ChannelConfigItem.fromJson(Map<String, dynamic> json) {
    final label = (json['label'] ?? 'In Restaurant Only').toString().trim();
    return ChannelConfigItem(
      id: (json['id'] ?? label).toString().trim(),
      label: label.isNotEmpty ? label : 'In Restaurant Only',
      iconKey: (json['icon'] ?? 'storefront').toString().trim(),
      enabled: json['enabled'] != false,
    );
  }
}

class SetDealConfig {
  // Theme colors
  final Color primaryColor;
  final Color mintBgColor;
  final Color lightMintCardColor;
  final Color mintBorderColor;
  final Color previewGradientStart;
  final Color previewGradientEnd;
  final Color previewBadgeColor;
  final Color previewBadgeTextColor;
  final Color savingsBadgeColor;
  final Color noticeBgColor;
  final Color noticeBorderColor;
  final Color noticeIconColor;
  final Color noticeTextColor;
  final String currencySymbol;

  // Labels & copy
  final String step1Title;
  final String previewSectionTitle;
  final String previewBadgePrefix;
  final String step2TitlePrefix;
  final String menuItemLabel;
  final String menuItemHint;
  final String originalPriceLabel;
  final String offerPriceLabel;
  final String originalPriceHint;
  final String offerPriceHint;
  final String availableThroughLabel;
  final String expiryDateLabel;
  final String expiryTimeLabel;
  final String step3Title;
  final String step3Subtitle;
  final String customSwipeLabel;
  final String swipeNoticeSingle;
  final String swipeNoticeMulti;
  final String cancelButtonText;
  final String saveButtonText;

  // Section visibility
  final bool showStepNumbers;
  final bool showLivePreview;
  final bool showSwipeNoticeBanner;
  final bool showAvailableThrough;
  final bool showExpirySection;
  final bool showSwipeCountSection;
  final bool allowCustomSwipeCount;

  // Dynamic offer types & channels
  final List<OfferTypeConfigItem> offerTypes;
  final String defaultOfferTypeId;
  final List<ChannelConfigItem> channels;
  final String defaultChannel;

  // Defaults
  final int defaultDiscountPercent;
  final int defaultExpiryDays;
  final String defaultExpiryTime;
  final List<int> swipePresets;
  final int defaultSwipeCount;
  final int maxSwipeCount;
  final List<String> presetFreeItems;

  const SetDealConfig({
    required this.primaryColor,
    required this.mintBgColor,
    required this.lightMintCardColor,
    required this.mintBorderColor,
    required this.previewGradientStart,
    required this.previewGradientEnd,
    required this.previewBadgeColor,
    required this.previewBadgeTextColor,
    required this.savingsBadgeColor,
    required this.noticeBgColor,
    required this.noticeBorderColor,
    required this.noticeIconColor,
    required this.noticeTextColor,
    required this.currencySymbol,
    required this.step1Title,
    required this.previewSectionTitle,
    required this.previewBadgePrefix,
    required this.step2TitlePrefix,
    required this.menuItemLabel,
    required this.menuItemHint,
    required this.originalPriceLabel,
    required this.offerPriceLabel,
    required this.originalPriceHint,
    required this.offerPriceHint,
    required this.availableThroughLabel,
    required this.expiryDateLabel,
    required this.expiryTimeLabel,
    required this.step3Title,
    required this.step3Subtitle,
    required this.customSwipeLabel,
    required this.swipeNoticeSingle,
    required this.swipeNoticeMulti,
    required this.cancelButtonText,
    required this.saveButtonText,
    required this.showStepNumbers,
    required this.showLivePreview,
    required this.showSwipeNoticeBanner,
    required this.showAvailableThrough,
    required this.showExpirySection,
    required this.showSwipeCountSection,
    required this.allowCustomSwipeCount,
    required this.offerTypes,
    required this.defaultOfferTypeId,
    required this.channels,
    required this.defaultChannel,
    required this.defaultDiscountPercent,
    required this.defaultExpiryDays,
    required this.defaultExpiryTime,
    required this.swipePresets,
    required this.defaultSwipeCount,
    required this.maxSwipeCount,
    required this.presetFreeItems,
  });

  List<OfferTypeConfigItem> get enabledOfferTypes {
    final list = offerTypes.where((o) => o.enabled).toList();
    return list.isNotEmpty ? list : SetDealConfig.defaults().offerTypes;
  }

  List<ChannelConfigItem> get enabledChannels {
    final list = channels.where((c) => c.enabled).toList();
    return list.isNotEmpty ? list : SetDealConfig.defaults().channels;
  }

  OfferTypeConfigItem get defaultOfferType {
    final enabled = enabledOfferTypes;
    for (final o in enabled) {
      if (o.id == defaultOfferTypeId) return o;
    }
    return enabled.first;
  }

  TimeOfDay get parsedDefaultExpiryTime {
    final parts = defaultExpiryTime.split(':');
    if (parts.length >= 2) {
      final h = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      if (h != null && m != null && h >= 0 && h < 24 && m >= 0 && m < 60) {
        return TimeOfDay(hour: h, minute: m);
      }
    }
    return const TimeOfDay(hour: 23, minute: 59);
  }

  static Color _parseHex(dynamic raw, Color fallback) {
    final s = (raw ?? '').toString().trim().replaceFirst('#', '');
    if (s.length == 6) {
      final v = int.tryParse('FF$s', radix: 16);
      if (v != null) return Color(v);
    } else if (s.length == 8) {
      final v = int.tryParse(s, radix: 16);
      if (v != null) return Color(v);
    }
    return fallback;
  }

  static String _str(dynamic raw, String fallback) {
    final s = (raw ?? '').toString().trim();
    return s.isNotEmpty ? s : fallback;
  }

  static bool _bool(dynamic raw, bool fallback) {
    if (raw is bool) return raw;
    if (raw == 'true' || raw == 1 || raw == '1') return true;
    if (raw == 'false' || raw == 0 || raw == '0') return false;
    return fallback;
  }

  static int _int(dynamic raw, int fallback, int minVal, int maxVal) {
    final n = int.tryParse((raw ?? '').toString());
    if (n == null) return fallback;
    return n.clamp(minVal, maxVal);
  }

  factory SetDealConfig.defaults() {
    return const SetDealConfig(
      primaryColor: Color(0xFF0A5C36),
      mintBgColor: Color(0xFFF3F7F5),
      lightMintCardColor: Color(0xFFE6F4EC),
      mintBorderColor: Color(0xFFB8DEC9),
      previewGradientStart: Color(0xFF5A0A18),
      previewGradientEnd: Color(0xFF2C040C),
      previewBadgeColor: Color(0xFFFAD055),
      previewBadgeTextColor: Color(0xFF33060E),
      savingsBadgeColor: Color(0xFF10B981),
      noticeBgColor: Color(0xFFFFF0F2),
      noticeBorderColor: Color(0xFFFFB3C0),
      noticeIconColor: Color(0xFFEF0028),
      noticeTextColor: Color(0xFF99001A),
      currencySymbol: '₹',
      step1Title: 'Offer type',
      previewSectionTitle: 'Live customer preview',
      previewBadgePrefix: 'LIMITED TIME',
      step2TitlePrefix: 'Deal details',
      menuItemLabel: 'Menu Item Name',
      menuItemHint: 'Enter menu item name (e.g., Chicken Tikka Masala)',
      originalPriceLabel: 'Original Price',
      offerPriceLabel: 'Offer Price',
      originalPriceHint: '20.00',
      offerPriceHint: '17.00',
      availableThroughLabel: 'Available Through',
      expiryDateLabel: 'Expiry Date',
      expiryTimeLabel: 'Expiry Time',
      step3Title: 'Deal Swipe Count',
      step3Subtitle: 'How many times can each user swipe to claim this deal?',
      customSwipeLabel: 'Custom swipe count:',
      swipeNoticeSingle: 'Swipe only in front of the shop to claim (1-time swipe only)',
      swipeNoticeMulti: 'Swipe only in front of the shop to claim (Can swipe {count} times)',
      cancelButtonText: 'Cancel',
      saveButtonText: 'Save deal',
      showStepNumbers: true,
      showLivePreview: true,
      showSwipeNoticeBanner: true,
      showAvailableThrough: true,
      showExpirySection: true,
      showSwipeCountSection: true,
      allowCustomSwipeCount: true,
      offerTypes: [
        OfferTypeConfigItem(id: 'flat_off', baseType: 'Flat off', label: 'Flat off', iconKey: 'local_offer', enabled: true),
        OfferTypeConfigItem(id: 'free_item', baseType: 'Free Item', label: 'Free Item', iconKey: 'card_giftcard', enabled: true),
        OfferTypeConfigItem(id: 'bogo', baseType: 'Buy 1 Get 1 Free', label: 'Buy 1 Get 1 Free', iconKey: 'shopping_cart', enabled: true),
        OfferTypeConfigItem(id: 'percent_off', baseType: 'Percent off', label: 'Percent off', iconKey: 'percent', enabled: true),
        OfferTypeConfigItem(id: 'menu_item_discount', baseType: 'Menu Item Discount', label: 'Menu Item Discount', iconKey: 'restaurant', enabled: true),
        OfferTypeConfigItem(id: 'free_delivery', baseType: 'Free Delivery', label: 'Free Delivery', iconKey: 'local_shipping', enabled: true),
        OfferTypeConfigItem(id: 'percent_periodic', baseType: 'Percent off with Periodic Budget', label: 'Percent off with Periodic Budget', iconKey: 'calendar', enabled: true),
        OfferTypeConfigItem(id: 'happy_hour', baseType: 'Happy Hour Promotion', label: 'Happy Hour Promotion', iconKey: 'clock', enabled: true),
        OfferTypeConfigItem(id: 'uber_one', baseType: 'Flat off (Uber One)', label: 'Flat off (Uber One)', iconKey: 'workspace_premium', enabled: true),
        OfferTypeConfigItem(id: 'bogo_schedule', baseType: 'BOGO (Custom Schedule)', label: 'BOGO (Custom Schedule)', iconKey: 'sync', enabled: true),
      ],
      defaultOfferTypeId: 'flat_off',
      channels: [
        ChannelConfigItem(id: 'in_restaurant', label: 'In Restaurant Only', iconKey: 'restaurant', enabled: true),
        ChannelConfigItem(id: 'takeaway', label: 'Takeaway', iconKey: 'shopping_bag', enabled: true),
        ChannelConfigItem(id: 'delivery', label: 'Delivery', iconKey: 'moped', enabled: true),
        ChannelConfigItem(id: 'collection', label: 'Collection', iconKey: 'storefront', enabled: true),
      ],
      defaultChannel: 'In Restaurant Only',
      defaultDiscountPercent: 15,
      defaultExpiryDays: 7,
      defaultExpiryTime: '23:59',
      swipePresets: [1, 2, 3, 5, 10],
      defaultSwipeCount: 1,
      maxSwipeCount: 100,
      presetFreeItems: [
        'Garlic Naan',
        'French Fries',
        'Soft Drink (300ml)',
        'Choco Lava Cake',
        'Mint Mojito',
      ],
    );
  }

  factory SetDealConfig.fromJson(Map<String, dynamic> json) {
    final def = SetDealConfig.defaults();
    final theme = json['theme'] is Map ? Map<String, dynamic>.from(json['theme']) : const <String, dynamic>{};
    final labels = json['labels'] is Map ? Map<String, dynamic>.from(json['labels']) : const <String, dynamic>{};
    final sections = json['sections'] is Map ? Map<String, dynamic>.from(json['sections']) : const <String, dynamic>{};
    final defaultsMap = json['defaults'] is Map ? Map<String, dynamic>.from(json['defaults']) : const <String, dynamic>{};

    final List<OfferTypeConfigItem> offers = [];
    if (json['offerTypes'] is List) {
      for (final item in (json['offerTypes'] as List)) {
        if (item is Map) {
          offers.add(OfferTypeConfigItem.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    final List<OfferTypeConfigItem> finalOffers = offers.isNotEmpty ? offers : def.offerTypes;

    final List<ChannelConfigItem> channels = [];
    if (json['channels'] is List) {
      for (final ch in (json['channels'] as List)) {
        if (ch is Map) {
          channels.add(ChannelConfigItem.fromJson(Map<String, dynamic>.from(ch)));
        }
      }
    }
    final List<ChannelConfigItem> finalChannels = channels.isNotEmpty ? channels : def.channels;

    final int maxSwipe = _int(defaultsMap['maxSwipeCount'], def.maxSwipeCount, 1, 999);
    final List<int> presets = [];
    if (defaultsMap['swipePresets'] is List) {
      for (final p in (defaultsMap['swipePresets'] as List)) {
        final n = int.tryParse(p.toString());
        if (n != null && n >= 1 && n <= maxSwipe && !presets.contains(n)) {
          presets.add(n);
        }
      }
      presets.sort();
    }
    final List<int> finalPresets = presets.isNotEmpty ? presets : def.swipePresets.where((n) => n <= maxSwipe).toList();

    final List<String> freeItems = [];
    if (defaultsMap['presetFreeItems'] is List) {
      for (final it in (defaultsMap['presetFreeItems'] as List)) {
        final s = it.toString().trim();
        if (s.isNotEmpty) freeItems.add(s);
      }
    }

    return SetDealConfig(
      primaryColor: _parseHex(theme['primaryColor'], def.primaryColor),
      mintBgColor: _parseHex(theme['mintBgColor'], def.mintBgColor),
      lightMintCardColor: _parseHex(theme['lightMintCardColor'], def.lightMintCardColor),
      mintBorderColor: _parseHex(theme['mintBorderColor'], def.mintBorderColor),
      previewGradientStart: _parseHex(theme['previewGradientStart'], def.previewGradientStart),
      previewGradientEnd: _parseHex(theme['previewGradientEnd'], def.previewGradientEnd),
      previewBadgeColor: _parseHex(theme['previewBadgeColor'], def.previewBadgeColor),
      previewBadgeTextColor: _parseHex(theme['previewBadgeTextColor'], def.previewBadgeTextColor),
      savingsBadgeColor: _parseHex(theme['savingsBadgeColor'], def.savingsBadgeColor),
      noticeBgColor: _parseHex(theme['noticeBgColor'], def.noticeBgColor),
      noticeBorderColor: _parseHex(theme['noticeBorderColor'], def.noticeBorderColor),
      noticeIconColor: _parseHex(theme['noticeIconColor'], def.noticeIconColor),
      noticeTextColor: _parseHex(theme['noticeTextColor'], def.noticeTextColor),
      currencySymbol: _str(theme['currencySymbol'], def.currencySymbol),
      step1Title: _str(labels['step1Title'], def.step1Title),
      previewSectionTitle: _str(labels['previewSectionTitle'], def.previewSectionTitle),
      previewBadgePrefix: _str(labels['previewBadgePrefix'], def.previewBadgePrefix),
      step2TitlePrefix: _str(labels['step2TitlePrefix'], def.step2TitlePrefix),
      menuItemLabel: _str(labels['menuItemLabel'], def.menuItemLabel),
      menuItemHint: _str(labels['menuItemHint'], def.menuItemHint),
      originalPriceLabel: _str(labels['originalPriceLabel'], def.originalPriceLabel),
      offerPriceLabel: _str(labels['offerPriceLabel'], def.offerPriceLabel),
      originalPriceHint: _str(labels['originalPriceHint'], def.originalPriceHint),
      offerPriceHint: _str(labels['offerPriceHint'], def.offerPriceHint),
      availableThroughLabel: _str(labels['availableThroughLabel'], def.availableThroughLabel),
      expiryDateLabel: _str(labels['expiryDateLabel'], def.expiryDateLabel),
      expiryTimeLabel: _str(labels['expiryTimeLabel'], def.expiryTimeLabel),
      step3Title: _str(labels['step3Title'], def.step3Title),
      step3Subtitle: _str(labels['step3Subtitle'], def.step3Subtitle),
      customSwipeLabel: _str(labels['customSwipeLabel'], def.customSwipeLabel),
      swipeNoticeSingle: _str(labels['swipeNoticeSingle'], def.swipeNoticeSingle),
      swipeNoticeMulti: _str(labels['swipeNoticeMulti'], def.swipeNoticeMulti),
      cancelButtonText: _str(labels['cancelButtonText'], def.cancelButtonText),
      saveButtonText: _str(labels['saveButtonText'], def.saveButtonText),
      showStepNumbers: _bool(sections['showStepNumbers'], def.showStepNumbers),
      showLivePreview: _bool(sections['showLivePreview'], def.showLivePreview),
      showSwipeNoticeBanner: _bool(sections['showSwipeNoticeBanner'], def.showSwipeNoticeBanner),
      showAvailableThrough: _bool(sections['showAvailableThrough'], def.showAvailableThrough),
      showExpirySection: _bool(sections['showExpirySection'], def.showExpirySection),
      showSwipeCountSection: _bool(sections['showSwipeCountSection'], def.showSwipeCountSection),
      allowCustomSwipeCount: _bool(sections['allowCustomSwipeCount'], def.allowCustomSwipeCount),
      offerTypes: finalOffers,
      defaultOfferTypeId: _str(json['defaultOfferTypeId'], finalOffers.first.id),
      channels: finalChannels,
      defaultChannel: _str(json['defaultChannel'], finalChannels.first.label),
      defaultDiscountPercent: _int(defaultsMap['defaultDiscountPercent'], def.defaultDiscountPercent, 1, 100),
      defaultExpiryDays: _int(defaultsMap['defaultExpiryDays'], def.defaultExpiryDays, 1, 365),
      defaultExpiryTime: _str(defaultsMap['defaultExpiryTime'], def.defaultExpiryTime),
      swipePresets: finalPresets.isNotEmpty ? finalPresets : [1],
      defaultSwipeCount: _int(defaultsMap['defaultSwipeCount'], def.defaultSwipeCount, 1, maxSwipe),
      maxSwipeCount: maxSwipe,
      presetFreeItems: freeItems.isNotEmpty ? freeItems : def.presetFreeItems,
    );
  }

  static IconData iconDataForKey(String key) {
    switch (key) {
      case 'local_offer':
        return Icons.local_offer;
      case 'card_giftcard':
        return Icons.card_giftcard;
      case 'shopping_cart':
        return Icons.shopping_cart;
      case 'percent':
        return Icons.percent;
      case 'restaurant':
        return Icons.restaurant;
      case 'local_shipping':
        return Icons.local_shipping;
      case 'calendar':
        return Icons.calendar_today_outlined;
      case 'clock':
        return Icons.access_time;
      case 'workspace_premium':
        return Icons.workspace_premium;
      case 'sync':
        return Icons.sync;
      case 'sparkles':
        return Icons.auto_awesome;
      case 'flame':
        return Icons.local_fire_department;
      case 'star':
        return Icons.star_rounded;
      case 'bolt':
        return Icons.bolt;
      case 'shopping_bag':
        return Icons.shopping_bag_outlined;
      case 'moped':
        return Icons.moped;
      case 'storefront':
        return Icons.storefront_outlined;
      case 'phone':
        return Icons.phone_android;
      case 'globe':
        return Icons.language;
      default:
        return Icons.local_offer;
    }
  }
}

class SetDealConfigService {
  SetDealConfigService._();
  static final SetDealConfigService instance = SetDealConfigService._();

  static const String _cacheKey = 'cached_set_deal_config_v1';

  final ValueNotifier<SetDealConfig> configNotifier = ValueNotifier<SetDealConfig>(
    SetDealConfig.defaults(),
  );

  bool _cacheLoaded = false;
  DateTime? _lastFetchAt;

  SetDealConfig get current => configNotifier.value;

  Future<void> initFromCache() async {
    if (_cacheLoaded) return;
    _cacheLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          configNotifier.value = SetDealConfig.fromJson(decoded);
        }
      }
    } catch (e) {
      debugPrint('[SetDealConfigService] Cache read warning: $e');
    }
  }

  Future<SetDealConfig> fetchConfig({bool forceRefresh = false}) async {
    await initFromCache();
    if (!forceRefresh &&
        _lastFetchAt != null &&
        DateTime.now().difference(_lastFetchAt!) < const Duration(seconds: 20)) {
      return configNotifier.value;
    }

    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/monetization/set-deal-config');
      final res = await http.get(uri).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        final rawCfg = body is Map && body['config'] is Map
            ? Map<String, dynamic>.from(body['config'] as Map)
            : (body is Map ? Map<String, dynamic>.from(body) : null);
        if (rawCfg != null) {
          final parsed = SetDealConfig.fromJson(rawCfg);
          configNotifier.value = parsed;
          _lastFetchAt = DateTime.now();
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_cacheKey, jsonEncode(rawCfg));
        }
      }
    } catch (e) {
      debugPrint('[SetDealConfigService] Fetch warning: $e');
    }

    return configNotifier.value;
  }

  Future<void> applyRealtimePayload(Map<String, dynamic> payload) async {
    try {
      final rawCfg = payload['config'] is Map
          ? Map<String, dynamic>.from(payload['config'] as Map)
          : null;
      if (rawCfg != null) {
        configNotifier.value = SetDealConfig.fromJson(rawCfg);
        _lastFetchAt = DateTime.now();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_cacheKey, jsonEncode(rawCfg));
      } else {
        await fetchConfig(forceRefresh: true);
      }
    } catch (e) {
      debugPrint('[SetDealConfigService] Realtime apply warning: $e');
    }
  }
}
