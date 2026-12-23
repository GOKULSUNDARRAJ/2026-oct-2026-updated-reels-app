import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'home_feed_utils.dart';
import '../services/set_deal_config_service.dart';

part 'deal_creation_bottom_sheet_ui_part.dart';

Future<void> showDealCreationBottomSheet({
  required BuildContext context,
  required Map<String, dynamic>? initialDeal,
  required ValueChanged<Map<String, dynamic>> onSaveDeal,
  required VoidCallback onCancelWhenEmpty,
}) async {
  // Load cached Set Deal config and trigger a fast live refresh from Admin Panel
  await SetDealConfigService.instance.initFromCache();
  await SetDealConfigService.instance
      .fetchConfig(forceRefresh: true)
      .timeout(
        const Duration(seconds: 2),
        onTimeout: () => SetDealConfigService.instance.current,
      );

  final prefs = await SharedPreferences.getInstance();
  final String savedShopName = (prefs.getString('userName') ??
          prefs.getString('username') ??
          '')
      .trim();
  final String savedShopPhoto = (prefs.getString('userPhoto') ?? '').trim();
  final List<String> cachedMenuNames =
      prefs.getStringList('cached_admin_menu_items') ?? const <String>[];

  if (!context.mounted) return;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return DealCreationBottomSheet(
        initialDeal: initialDeal,
        shopName: savedShopName.isNotEmpty ? savedShopName : 'Saffron Kitchen',
        shopPhotoUrl: savedShopPhoto,
        extraMenuNames: cachedMenuNames,
        onSaveDeal: (dealMap) {
          onSaveDeal(dealMap);
          Navigator.of(ctx).pop();
        },
        onCancel: () {
          if (initialDeal == null) {
            onCancelWhenEmpty();
          }
          Navigator.of(ctx).pop();
        },
      );
    },
  );
}

class MenuCatalogItem {
  final String name;
  final double price;
  final String category;

  const MenuCatalogItem({
    required this.name,
    required this.price,
    required this.category,
  });
}

class DealCreationBottomSheet extends StatefulWidget {
  final Map<String, dynamic>? initialDeal;
  final String shopName;
  final String shopPhotoUrl;
  final List<String> extraMenuNames;
  final ValueChanged<Map<String, dynamic>> onSaveDeal;
  final VoidCallback onCancel;

  const DealCreationBottomSheet({
    super.key,
    required this.initialDeal,
    required this.shopName,
    required this.shopPhotoUrl,
    this.extraMenuNames = const <String>[],
    required this.onSaveDeal,
    required this.onCancel,
  });

  @override
  State<DealCreationBottomSheet> createState() => _DealCreationBottomSheetState();
}

class _DealCreationBottomSheetState extends State<DealCreationBottomSheet> {
  static const Color _fieldBorder = Color(0xFFDCE4E0);
  static const Color _errorRed = Color(0xFFDC2626);

  SetDealConfig get _cfg => SetDealConfigService.instance.current;
  Color get _accentPrimary => _cfg.primaryColor;
  Color get _cardMintBg => _cfg.mintBgColor;
  Color get _summaryCardBg => _cfg.lightMintCardColor;
  Color get _summaryCardBorder => _cfg.mintBorderColor;

  static const List<String> _validOfferTypes = [
    'Flat off',
    'Free Item',
    'Buy 1 Get 1 Free',
    'Percent off',
    'Menu Item Discount',
    'Free Delivery',
    'Percent off with Periodic Budget',
    'Happy Hour Promotion',
    'Flat off (Uber One)',
    'BOGO (Custom Schedule)',
  ];

  static const List<MenuCatalogItem> _defaultMenuCatalog = [
    MenuCatalogItem(
      name: 'Chicken Tikka Masala',
      price: 220.00,
      category: 'Chef Specials',
    ),
    MenuCatalogItem(
      name: 'Chicken Burger',
      price: 150.00,
      category: 'Burgers & Wraps',
    ),
    MenuCatalogItem(
      name: 'Chicken Biryani',
      price: 240.00,
      category: 'Biryani & Rice',
    ),
    MenuCatalogItem(
      name: '12-inch Margherita Pizza',
      price: 299.00,
      category: 'Woodfired Pizzas',
    ),
    MenuCatalogItem(
      name: 'Crispy Chilli Beef',
      price: 210.00,
      category: 'Asian Wok',
    ),
    MenuCatalogItem(
      name: 'Starters & Mocktails Platter',
      price: 180.00,
      category: 'Starters & Drinks',
    ),
    MenuCatalogItem(
      name: 'Flat White & Croissant',
      price: 120.00,
      category: 'Cafe & Bakery',
    ),
  ];

  static const List<String> _allDeliveryMethods = [
    'Standard Delivery',
    'Express Delivery',
    'Shop Own Fleet',
    'Partner Delivery',
  ];

  static const List<String> _allDaysOfWeek = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  late final List<MenuCatalogItem> _existingMenuCatalog;
  late String _selectedOfferId;

  OfferTypeConfigItem get _activeOfferItem {
    final enabled = _cfg.enabledOfferTypes;
    for (final item in enabled) {
      if (item.id == _selectedOfferId) return item;
    }
    return _cfg.defaultOfferType;
  }

  /// Underlying calculation engine / template key (one of _validOfferTypes)
  String get _selectedOfferType => _activeOfferItem.baseType;

  /// Dynamic display label configured by Admin Panel
  String get _selectedOfferLabel => _activeOfferItem.label;

  void _onConfigUpdated() {
    if (!mounted) return;
    final enabledOffers = _cfg.enabledOfferTypes;
    if (!enabledOffers.any((o) => o.id == _selectedOfferId)) {
      _selectedOfferId = _cfg.defaultOfferType.id;
    }
    final enabledChannels = _cfg.enabledChannels;
    if (!enabledChannels.any((c) => c.label == _availableChannel)) {
      _availableChannel = _cfg.defaultChannel;
    }
    if (_selectedSwipeLimit > _cfg.maxSwipeCount) {
      _selectedSwipeLimit = _cfg.maxSwipeCount;
      _swipeLimitController.text = _selectedSwipeLimit.toString();
      _maxRedemptionsController.text = _selectedSwipeLimit.toString();
    }
    setState(() {});
  }

  // Shared & preserved controllers across offer types
  late final TextEditingController _menuItemController;
  late final TextEditingController _originalPriceController;
  late final TextEditingController _offerPriceController;
  late final TextEditingController _discountPercentController;
  late final TextEditingController _discountFixedController;
  late final TextEditingController _freeItemNameController;
  late final TextEditingController _freeItemQtyController;
  late final TextEditingController _minPurchaseQtyController;
  late final TextEditingController _bogoBuyQtyController;
  late final TextEditingController _bogoFreeQtyController;
  late final TextEditingController _maxRedemptionsController;
  late final TextEditingController _freeDeliveryTitleController;
  late final TextEditingController _minOrderValueController;
  late final TextEditingController _maxDeliveryCapController;
  late final TextEditingController _periodicBudgetController;
  late final TextEditingController _swipeLimitController;

  // Discount type for Menu Item Discount & Happy Hour ('Fixed Amount' | 'Percentage')
  String _discountMode = 'Percentage';
  String? _selectedCatalogMenuItem;
  String _periodicBudgetPeriod = 'Weekly';

  // Free Delivery methods
  final Set<String> _selectedDeliveryMethods = {
    'Standard Delivery',
    'Shop Own Fleet',
  };

  // Happy Hour / Custom Schedule fields
  TimeOfDay _happyHourStart = const TimeOfDay(hour: 16, minute: 0);
  TimeOfDay _happyHourEnd = const TimeOfDay(hour: 19, minute: 0);
  final Set<String> _selectedHappyHourDays = {
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
  };

  // Shared availability & expiry state
  late String _availableChannel;
  late bool _hasPickedExpiryDate;
  late bool _hasPickedExpiryTime;
  late DateTime _selectedExpiryDate;
  late TimeOfDay _selectedExpiryTime;
  late int _selectedSwipeLimit;

  bool _showValidationErrors = false;

  @override
  void initState() {
    super.initState();

    final List<MenuCatalogItem> mergedCatalog = List<MenuCatalogItem>.from(
      _defaultMenuCatalog,
    );
    for (final rawName in widget.extraMenuNames) {
      final trimmed = rawName.trim();
      if (trimmed.isEmpty) continue;
      final alreadyExists = mergedCatalog.any(
        (m) => m.name.toLowerCase() == trimmed.toLowerCase(),
      );
      if (!alreadyExists) {
        mergedCatalog.add(
          MenuCatalogItem(
            name: trimmed,
            price: 180.00,
            category: 'Shop Menu',
          ),
        );
      }
    }
    _existingMenuCatalog = mergedCatalog;

    SetDealConfigService.instance.configNotifier.addListener(_onConfigUpdated);

    final deal = widget.initialDeal;
    final hasSavedDeal = deal != null;

    final enabledOffers = _cfg.enabledOfferTypes;
    String resolvedOfferId = _cfg.defaultOfferType.id;
    if (hasSavedDeal) {
      final rawOfferId = (deal['offerTypeId'] ?? '').toString().trim();
      final rawOfferLabel = (deal['offerType'] ?? '').toString().trim();
      final rawBaseType = (deal['offerBaseType'] ?? '').toString().trim();
      OfferTypeConfigItem? matched;
      for (final o in enabledOffers) {
        if (rawOfferId.isNotEmpty && o.id == rawOfferId) {
          matched = o;
          break;
        }
      }
      if (matched == null && rawOfferLabel.isNotEmpty) {
        for (final o in enabledOffers) {
          if (o.label.toLowerCase() == rawOfferLabel.toLowerCase() ||
              o.baseType.toLowerCase() == rawOfferLabel.toLowerCase()) {
            matched = o;
            break;
          }
        }
      }
      if (matched == null && rawBaseType.isNotEmpty) {
        for (final o in enabledOffers) {
          if (o.baseType.toLowerCase() == rawBaseType.toLowerCase()) {
            matched = o;
            break;
          }
        }
      }
      if (matched != null) {
        resolvedOfferId = matched.id;
      }
    }
    _selectedOfferId = resolvedOfferId;
    final String initialType = _selectedOfferType;

    final String initialBuy =
        hasSavedDeal ? (deal['buyProduct'] ?? '').toString() : '';
    final String initialGet =
        hasSavedDeal ? (deal['getProduct'] ?? '').toString() : '';
    final String rawOrig = hasSavedDeal
        ? _stripCurrency(deal['originalPrice'])
        : '';
    final String rawOffer = hasSavedDeal
        ? _stripCurrency(deal['offerPrice'] ?? deal['price'])
        : '';
    final String rawDiscAmt = hasSavedDeal
        ? _stripCurrency(deal['discountAmount'] ?? deal['discountValue'])
        : '';
    final String rawDiscPct = hasSavedDeal
        ? _stripCurrency(deal['discountPercentage'] ?? deal['discount'])
        : '';

    _menuItemController = TextEditingController(text: initialBuy);
    _originalPriceController = TextEditingController(text: rawOrig);

    String initialOfferPriceText = rawOffer;
    if (initialOfferPriceText.isEmpty &&
        rawOrig.isNotEmpty &&
        rawDiscAmt.isNotEmpty) {
      final o = double.tryParse(rawOrig) ?? 0;
      final d = double.tryParse(rawDiscAmt) ?? 0;
      if (o > d && d > 0) {
        initialOfferPriceText = (o - d).toStringAsFixed(2);
      }
    }
    _offerPriceController = TextEditingController(text: initialOfferPriceText);

    _discountPercentController = TextEditingController(
      text: rawDiscPct.isNotEmpty
          ? rawDiscPct
          : _cfg.defaultDiscountPercent.toString(),
    );
    _discountFixedController = TextEditingController(
      text: rawDiscAmt.isNotEmpty ? rawDiscAmt : '',
    );

    if (hasSavedDeal && deal['discountMode'] != null) {
      final m = deal['discountMode'].toString();
      if (m == 'Fixed Amount' || m == 'Percentage') {
        _discountMode = m;
      }
    }

    for (final item in _existingMenuCatalog) {
      if (item.name.toLowerCase() == initialBuy.trim().toLowerCase()) {
        _selectedCatalogMenuItem = item.name;
        break;
      }
    }

    _freeItemNameController = TextEditingController(
      text: initialGet.isNotEmpty && !_validOfferTypes.contains(initialGet)
          ? initialGet
          : '',
    );
    _freeItemQtyController = TextEditingController(
      text: (deal?['freeItemQuantity'] ?? '1').toString(),
    );
    _minPurchaseQtyController = TextEditingController(
      text: (deal?['minPurchaseQuantity'] ?? '1').toString(),
    );
    _bogoBuyQtyController = TextEditingController(
      text: (deal?['requiredPurchaseQuantity'] ?? '1').toString(),
    );
    _bogoFreeQtyController = TextEditingController(
      text: (deal?['freeQuantity'] ?? '1').toString(),
    );

    _selectedSwipeLimit = int.tryParse(
          (deal?['dealSwipeLimit'] ??
                  deal?['maxSwipes'] ??
                  deal?['maxRedemptions'] ??
                  _cfg.defaultSwipeCount.toString())
              .toString(),
        ) ??
        _cfg.defaultSwipeCount;
    _selectedSwipeLimit = _selectedSwipeLimit.clamp(1, _cfg.maxSwipeCount);

    _maxRedemptionsController = TextEditingController(
      text: (deal?['maxRedemptions'] ?? _selectedSwipeLimit).toString(),
    );
    _swipeLimitController = TextEditingController(
      text: _selectedSwipeLimit.toString(),
    );

    _freeDeliveryTitleController = TextEditingController(
      text: hasSavedDeal && initialType == 'Free Delivery'
          ? (deal['title'] ?? 'Free Delivery on Orders').toString()
          : 'Free Delivery on Orders',
    );
    _minOrderValueController = TextEditingController(
      text: _stripCurrency(deal?['minOrderValue']),
    );
    _maxDeliveryCapController = TextEditingController(
      text: _stripCurrency(deal?['maxDeliveryCap']),
    );
    _periodicBudgetController = TextEditingController(
      text: _stripCurrency(deal?['periodicBudgetCap']),
    );

    if (deal?['deliveryMethods'] is List) {
      final methods = (deal!['deliveryMethods'] as List)
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList();
      if (methods.isNotEmpty) {
        _selectedDeliveryMethods
            ..clear()
            ..addAll(methods);
      }
    }

    if (deal?['happyHourDays'] is List) {
      final days = (deal!['happyHourDays'] as List)
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList();
      if (days.isNotEmpty) {
        _selectedHappyHourDays
            ..clear()
            ..addAll(days);
      }
    }

    if (deal?['happyHourStart'] != null) {
      final parsed = _parseTimeOfDay(deal!['happyHourStart'].toString());
      if (parsed != null) _happyHourStart = parsed;
    }
    if (deal?['happyHourEnd'] != null) {
      final parsed = _parseTimeOfDay(deal!['happyHourEnd'].toString());
      if (parsed != null) _happyHourEnd = parsed;
    }

    final enabledChannelLabels =
        _cfg.enabledChannels.map((c) => c.label).toList();
    String rawChannel = (deal?['availableThrough'] ?? _cfg.defaultChannel)
        .toString()
        .trim();
    if (rawChannel.toLowerCase() == 'in restaurant only' &&
        enabledChannelLabels.contains('In Restaurant Only')) {
      rawChannel = 'In Restaurant Only';
    } else if (rawChannel.toLowerCase() == 'app' &&
        enabledChannelLabels.contains('Takeaway')) {
      rawChannel = 'Takeaway';
    }
    if (!enabledChannelLabels.contains(rawChannel)) {
      rawChannel = enabledChannelLabels.contains(_cfg.defaultChannel)
          ? _cfg.defaultChannel
          : enabledChannelLabels.first;
    }
    _availableChannel = rawChannel;

    final DateTime? existingExpiryDt =
        (deal?['dealExpiryDateTime'] ?? deal?['dealExpiry']) != null
            ? parseDealExpiryDateTime(
                deal!['dealExpiryDateTime'] ?? deal['dealExpiry'],
              )
            : null;
    _hasPickedExpiryDate = existingExpiryDt != null;
    _hasPickedExpiryTime = existingExpiryDt != null;
    _selectedExpiryDate = existingExpiryDt != null
        ? DateTime(
            existingExpiryDt.year,
            existingExpiryDt.month,
            existingExpiryDt.day,
          )
        : DateTime.now().add(Duration(days: _cfg.defaultExpiryDays));
    _selectedExpiryTime = existingExpiryDt != null
        ? TimeOfDay(
            hour: existingExpiryDt.hour,
            minute: existingExpiryDt.minute,
          )
        : _cfg.parsedDefaultExpiryTime;
  }

  @override
  void dispose() {
    SetDealConfigService.instance.configNotifier.removeListener(_onConfigUpdated);
    _menuItemController.dispose();
    _originalPriceController.dispose();
    _offerPriceController.dispose();
    _discountPercentController.dispose();
    _discountFixedController.dispose();
    _freeItemNameController.dispose();
    _freeItemQtyController.dispose();
    _minPurchaseQtyController.dispose();
    _bogoBuyQtyController.dispose();
    _bogoFreeQtyController.dispose();
    _maxRedemptionsController.dispose();
    _freeDeliveryTitleController.dispose();
    _minOrderValueController.dispose();
    _maxDeliveryCapController.dispose();
    _periodicBudgetController.dispose();
    _swipeLimitController.dispose();
    super.dispose();
  }

  static String _stripCurrency(dynamic value) {
    if (value == null) return '';
    return value.toString().replaceAll(RegExp(r'[^0-9.]'), '');
  }

  static TimeOfDay? _parseTimeOfDay(String raw) {
    final parts = raw.split(':');
    if (parts.length >= 2) {
      final h = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      if (h != null && m != null && h >= 0 && h < 24 && m >= 0 && m < 60) {
        return TimeOfDay(hour: h, minute: m);
      }
    }
    return null;
  }

  String _formatCurrency(double amount) {
    return '${_cfg.currencySymbol}${amount.toStringAsFixed(2)}';
  }

  static String _formatPercent(double pct) {
    if (pct <= 0) return '0%';
    final rounded = (pct * 10).round() / 10.0;
    return rounded == rounded.roundToDouble()
        ? '${rounded.toInt()}%'
        : '${rounded.toStringAsFixed(1)}%';
  }

  String _formatTime12h(TimeOfDay t) {
    final int hour12 = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final String minStr = t.minute.toString().padLeft(2, '0');
    final String period = t.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour12:$minStr $period';
  }

  bool get _isHappyHourTimeValid {
    final int startMins = _happyHourStart.hour * 60 + _happyHourStart.minute;
    final int endMins = _happyHourEnd.hour * 60 + _happyHourEnd.minute;
    return endMins > startMins;
  }

  double get _origPrice =>
      double.tryParse(_stripCurrency(_originalPriceController.text)) ?? 0.0;

  double get _directOfferPrice =>
      double.tryParse(_stripCurrency(_offerPriceController.text)) ?? 0.0;

  double get _discountPct =>
      double.tryParse(_stripCurrency(_discountPercentController.text)) ?? 0.0;

  double get _discountFixed =>
      double.tryParse(_stripCurrency(_discountFixedController.text)) ?? 0.0;

  int get _freeItemQty {
    final v = int.tryParse(_freeItemQtyController.text.trim()) ?? 1;
    return v < 1 ? 1 : v;
  }

  int get _minPurchaseQty {
    final v = int.tryParse(_minPurchaseQtyController.text.trim()) ?? 1;
    return v < 1 ? 1 : v;
  }

  int get _bogoBuyQty {
    final v = int.tryParse(_bogoBuyQtyController.text.trim()) ?? 1;
    return v < 1 ? 1 : v;
  }

  int get _bogoFreeQty {
    final v = int.tryParse(_bogoFreeQtyController.text.trim()) ?? 1;
    return v < 1 ? 1 : v;
  }

  int get _maxRedemptions {
    final v = int.tryParse(_maxRedemptionsController.text.trim()) ?? 1;
    return v < 1 ? 1 : v;
  }

  // Dynamic Calculations per Offer Type
  double get _calculatedSavings {
    switch (_selectedOfferType) {
      case 'Flat off':
      case 'Flat off (Uber One)':
        if (_origPrice > 0 &&
            _directOfferPrice > 0 &&
            _directOfferPrice < _origPrice) {
          return _origPrice - _directOfferPrice;
        }
        return 0.0;
      case 'Percent off':
      case 'Percent off with Periodic Budget':
        if (_origPrice > 0 && _discountPct > 0 && _discountPct <= 100) {
          return _origPrice * (_discountPct / 100.0);
        }
        return 0.0;
      case 'Menu Item Discount':
      case 'Happy Hour Promotion':
        if (_origPrice <= 0) return 0.0;
        if (_discountMode == 'Fixed Amount') {
          if (_discountFixed > 0 && _discountFixed < _origPrice) {
            return _discountFixed;
          }
          return 0.0;
        } else {
          if (_discountPct > 0 && _discountPct <= 100) {
            return _origPrice * (_discountPct / 100.0);
          }
          return 0.0;
        }
      case 'Buy 1 Get 1 Free':
      case 'BOGO (Custom Schedule)':
        if (_origPrice > 0) {
          return _origPrice * _bogoFreeQty;
        }
        return 0.0;
      default:
        return 0.0;
    }
  }

  double get _calculatedDiscountPercent {
    switch (_selectedOfferType) {
      case 'Flat off':
      case 'Flat off (Uber One)':
        if (_origPrice > 0 && _calculatedSavings > 0) {
          return (_calculatedSavings / _origPrice) * 100.0;
        }
        return 0.0;
      case 'Percent off':
      case 'Percent off with Periodic Budget':
        return _discountPct.clamp(0.0, 100.0);
      case 'Menu Item Discount':
      case 'Happy Hour Promotion':
        if (_discountMode == 'Percentage') {
          return _discountPct.clamp(0.0, 100.0);
        }
        if (_origPrice > 0 && _calculatedSavings > 0) {
          return (_calculatedSavings / _origPrice) * 100.0;
        }
        return 0.0;
      default:
        return 0.0;
    }
  }

  double get _calculatedOfferPrice {
    switch (_selectedOfferType) {
      case 'Flat off':
      case 'Flat off (Uber One)':
        return _directOfferPrice;
      case 'Percent off':
      case 'Percent off with Periodic Budget':
        if (_origPrice > 0 && _discountPct >= 1 && _discountPct <= 100) {
          return math.max(0.0, _origPrice * (1.0 - _discountPct / 100.0));
        }
        return _origPrice;
      case 'Menu Item Discount':
      case 'Happy Hour Promotion':
        if (_origPrice <= 0) return 0.0;
        return math.max(0.0, _origPrice - _calculatedSavings);
      case 'Buy 1 Get 1 Free':
      case 'BOGO (Custom Schedule)':
        return _origPrice * _bogoBuyQty;
      case 'Free Item':
        return _origPrice * _minPurchaseQty;
      case 'Free Delivery':
        return 0.0;
      default:
        return _origPrice;
    }
  }

  String? _validateCurrentOffer() {
    final itemName = _menuItemController.text.trim();
    final cur = _cfg.currencySymbol;

    switch (_selectedOfferType) {
      case 'Flat off':
      case 'Flat off (Uber One)':
        if (itemName.isEmpty) {
          return 'Please enter the menu item name.';
        }
        if (_origPrice <= 0) {
          return 'Original price must be greater than ${cur}0.';
        }
        if (_directOfferPrice <= 0) {
          return 'Offer price must be greater than ${cur}0.';
        }
        if (_directOfferPrice >= _origPrice) {
          return 'Offer price must be less than the original price (${_formatCurrency(_origPrice)}).';
        }
        break;

      case 'Free Item':
        if (itemName.isEmpty) {
          return 'Please enter the qualifying purchase item name.';
        }
        if (_origPrice <= 0) {
          return 'Purchase item price must be greater than ${cur}0.';
        }
        if (_freeItemNameController.text.trim().isEmpty) {
          return 'Please select or enter the free item name.';
        }
        if ((int.tryParse(_freeItemQtyController.text.trim()) ?? 0) < 1) {
          return 'Free item quantity must be at least 1.';
        }
        if ((int.tryParse(_minPurchaseQtyController.text.trim()) ?? 0) < 1) {
          return 'Minimum purchase quantity must be at least 1.';
        }
        break;

      case 'Buy 1 Get 1 Free':
        if (itemName.isEmpty) {
          return 'Please enter the menu item name.';
        }
        if (_origPrice <= 0) {
          return 'Regular price per item must be greater than ${cur}0.';
        }
        if ((int.tryParse(_bogoBuyQtyController.text.trim()) ?? 0) < 1) {
          return 'Required purchase quantity must be at least 1.';
        }
        if ((int.tryParse(_bogoFreeQtyController.text.trim()) ?? 0) < 1) {
          return 'Free quantity must be at least 1.';
        }
        if ((int.tryParse(_maxRedemptionsController.text.trim()) ?? 0) < 1) {
          return 'Maximum redemptions per customer must be at least 1.';
        }
        break;

      case 'Percent off':
      case 'Percent off with Periodic Budget':
        if (itemName.isEmpty) {
          return 'Please enter the menu item name.';
        }
        if (_origPrice <= 0) {
          return 'Original price must be greater than ${cur}0.';
        }
        if (_discountPct < 1 || _discountPct > 100) {
          return 'Discount percentage must be between 1% and 100%.';
        }
        if (_selectedOfferType == 'Percent off with Periodic Budget') {
          final budgetVal =
              double.tryParse(_stripCurrency(_periodicBudgetController.text)) ??
                  0;
          if (budgetVal <= 0) {
            return 'Please enter a valid periodic budget cap greater than ${cur}0.';
          }
        }
        break;

      case 'Menu Item Discount':
        if (itemName.isEmpty) {
          return 'Please select or enter a menu item.';
        }
        if (_origPrice <= 0) {
          return 'Original price must be greater than ${cur}0.';
        }
        if (_discountMode == 'Fixed Amount') {
          if (_discountFixed <= 0 || _discountFixed >= _origPrice) {
            return 'Fixed discount must be greater than ${cur}0 and less than original price.';
          }
        } else {
          if (_discountPct < 1 || _discountPct > 100) {
            return 'Discount percentage must be between 1% and 100%.';
          }
        }
        break;

      case 'Free Delivery':
        if (_freeDeliveryTitleController.text.trim().isEmpty) {
          return 'Please enter an offer title for Free Delivery.';
        }
        final minOrdRaw = _minOrderValueController.text.trim();
        if (minOrdRaw.isNotEmpty &&
            (double.tryParse(minOrdRaw) == null ||
                double.parse(minOrdRaw) < 0)) {
          return 'Minimum order value cannot be negative.';
        }
        final capRaw = _maxDeliveryCapController.text.trim();
        if (capRaw.isNotEmpty &&
            (double.tryParse(capRaw) == null || double.parse(capRaw) < 0)) {
          return 'Maximum delivery discount cap cannot be negative.';
        }
        if (_selectedDeliveryMethods.isEmpty) {
          return 'Please select at least one applicable delivery method.';
        }
        break;

      case 'Happy Hour Promotion':
        if (itemName.isEmpty) {
          return 'Please enter the menu item or applicable menu items.';
        }
        if (_origPrice <= 0) {
          return 'Original price must be greater than ${cur}0.';
        }
        if (_discountMode == 'Fixed Amount') {
          if (_discountFixed <= 0 || _discountFixed >= _origPrice) {
            return 'Fixed discount must be greater than ${cur}0 and less than original price.';
          }
        } else {
          if (_discountPct < 1 || _discountPct > 100) {
            return 'Discount percentage must be between 1% and 100%.';
          }
        }
        if (!_isHappyHourTimeValid) {
          return 'Happy Hour end time must be later than start time.';
        }
        if (_selectedHappyHourDays.isEmpty) {
          return 'Please select at least one applicable day for Happy Hour.';
        }
        break;

      case 'BOGO (Custom Schedule)':
        if (itemName.isEmpty) {
          return 'Please enter the Buy item name.';
        }
        if (_origPrice <= 0) {
          return 'Regular price per item must be greater than ${cur}0.';
        }
        if (!_isHappyHourTimeValid) {
          return 'Schedule end time must be later than start time.';
        }
        if (_selectedHappyHourDays.isEmpty) {
          return 'Please select at least one applicable day.';
        }
        break;
    }

    return null;
  }

  // Preview Data Computation
  Map<String, String> _buildPreviewContent() {
    final String item = _menuItemController.text.trim().isNotEmpty
        ? _menuItemController.text.trim()
        : (_selectedOfferType == 'Buy 1 Get 1 Free' ||
                _selectedOfferType == 'Free Item'
            ? 'Chicken Burger'
            : 'Chicken Tikka Masala');
    final String freeItem = _freeItemNameController.text.trim().isNotEmpty
        ? _freeItemNameController.text.trim()
        : 'Garlic Naan';

    final String badgePrefix = _cfg.previewBadgePrefix;
    final String offerLabel = _selectedOfferLabel;
    String badge = '$badgePrefix · ${offerLabel.toUpperCase()}';
    String title = '$offerLabel · $item';
    String priceLine = '';
    String savingsBadge = '';
    String extraInfoLine = '';
    String description = '';

    switch (_selectedOfferType) {
      case 'Flat off':
      case 'Flat off (Uber One)':
        final double origHint = double.tryParse(_cfg.originalPriceHint) ?? 20.0;
        final double offerHint = double.tryParse(_cfg.offerPriceHint) ?? 17.0;
        final double orig = _origPrice > 0 ? _origPrice : origHint;
        final double offer =
            (_directOfferPrice > 0 && _directOfferPrice < orig)
                ? _directOfferPrice
                : (_directOfferPrice > 0 ? _directOfferPrice : offerHint);
        final double sav = math.max(0.0, orig - offer);
        final double pct = orig > 0 ? (sav / orig) * 100.0 : 0.0;
        badge = _selectedOfferType == 'Flat off (Uber One)'
            ? 'UBER ONE · ${offerLabel.toUpperCase()}'
            : '$badgePrefix · ${offerLabel.toUpperCase()}';
        title = '$offerLabel · $item';
        priceLine =
            'Original ${_formatCurrency(orig)}  →  Offer ${_formatCurrency(offer)}';
        if (sav > 0) {
          savingsBadge =
              'Save ${_formatCurrency(sav)} · ${_formatPercent(pct)} OFF';
        }
        final minOrd =
            double.tryParse(_stripCurrency(_minOrderValueController.text)) ?? 0;
        if (_selectedOfferType == 'Flat off (Uber One)' && minOrd > 0) {
          extraInfoLine = 'Uber One Members · Min. order ${_formatCurrency(minOrd)}';
        }
        description =
            'Enjoy $item for ${_formatCurrency(offer)} (was ${_formatCurrency(orig)}). ${savingsBadge.isNotEmpty ? '$savingsBadge. ' : ''}Available: $_availableChannel.';
        break;

      case 'Buy 1 Get 1 Free':
        final int buyQ = _bogoBuyQty;
        final int freeQ = _bogoFreeQty;
        final int totalQ = buyQ + freeQ;
        final double unitPrice = _origPrice > 0 ? _origPrice : 20.0;
        final double payable = unitPrice * buyQ;
        final double effectiveUnit = totalQ > 0 ? payable / totalQ : unitPrice;
        badge = 'BUY $buyQ GET $freeQ FREE';
        title = 'Buy $buyQ $item, Get $freeQ Free';
        priceLine =
            'Pay ${_formatCurrency(payable)} for $buyQ · Receive $totalQ items';
        savingsBadge =
            '$freeQ Free · Effective ${_formatCurrency(effectiveUnit)}/item';
        extraInfoLine =
            'Max $_maxRedemptions redemption${_maxRedemptions == 1 ? '' : 's'} per customer';
        description =
            'Buy $buyQ $item at ${_formatCurrency(payable)} and get $freeQ free ($totalQ items total, effective ${_formatCurrency(effectiveUnit)} per item).';
        break;

      case 'Percent off':
      case 'Percent off with Periodic Budget':
        final double orig = _origPrice > 0 ? _origPrice : 200.0;
        final double pct =
            (_discountPct >= 1 && _discountPct <= 100) ? _discountPct : _cfg.defaultDiscountPercent.toDouble();
        final double offer = orig * (1.0 - pct / 100.0);
        final double sav = orig - offer;
        badge = '$badgePrefix · ${_formatPercent(pct)} OFF';
        title = '${_formatPercent(pct)} Off · $item';
        priceLine =
            'Original ${_formatCurrency(orig)}  →  Offer ${_formatCurrency(offer)}';
        savingsBadge =
            'Save ${_formatCurrency(sav)} · ${_formatPercent(pct)} OFF';
        if (_selectedOfferType == 'Percent off with Periodic Budget') {
          final double cap =
              double.tryParse(_stripCurrency(_periodicBudgetController.text)) ??
                  0;
          if (cap > 0) {
            extraInfoLine =
                '$_periodicBudgetPeriod budget cap: ${_formatCurrency(cap)}';
          }
        }
        description =
            'Get ${_formatPercent(pct)} off on $item! Pay ${_formatCurrency(offer)} instead of ${_formatCurrency(orig)} (Save ${_formatCurrency(sav)}).';
        break;

      case 'Free Item':
        final int minBuy = _minPurchaseQty;
        final int freeQ = _freeItemQty;
        final double unitPrice = _origPrice > 0 ? _origPrice : 150.0;
        final double totalPayable = unitPrice * minBuy;
        badge = '$badgePrefix · ${offerLabel.toUpperCase()}';
        title =
            'Buy ${minBuy > 1 ? '$minBuy ' : ''}$item, Get $freeQ $freeItem Free';
        priceLine =
            'Purchase: $minBuy × $item (${_formatCurrency(totalPayable)})';
        savingsBadge = 'FREE: $freeQ × $freeItem';
        description =
            'Order $minBuy × $item for ${_formatCurrency(totalPayable)} and receive $freeQ × $freeItem absolutely free.';
        break;

      case 'Menu Item Discount':
        final double orig = _origPrice > 0 ? _origPrice : 220.0;
        final double sav = _origPrice > 0
            ? _calculatedSavings
            : orig * 0.15;
        final double offer = math.max(0.0, orig - sav);
        final double pct = orig > 0 ? (sav / orig) * 100.0 : 15.0;
        badge = 'MENU ITEM DISCOUNT · ${_formatPercent(pct)} OFF';
        title = _discountMode == 'Fixed Amount' && sav > 0
            ? '${_formatCurrency(sav)} Off · $item'
            : '${_formatPercent(pct)} Off · $item';
        priceLine =
            'Original ${_formatCurrency(orig)}  →  Offer ${_formatCurrency(offer)}';
        savingsBadge =
            'Save ${_formatCurrency(sav)} · ${_formatPercent(pct)} OFF';
        description =
            'Special menu item discount on $item: now ${_formatCurrency(offer)} (was ${_formatCurrency(orig)}, save ${_formatCurrency(sav)}).';
        break;

      case 'Free Delivery':
        final String customTitle =
            _freeDeliveryTitleController.text.trim().isNotEmpty
                ? _freeDeliveryTitleController.text.trim()
                : 'Free Delivery on Orders';
        final double minOrd =
            double.tryParse(_stripCurrency(_minOrderValueController.text)) ?? 0;
        final double cap =
            double.tryParse(_stripCurrency(_maxDeliveryCapController.text)) ??
                0;
        badge = 'FREE DELIVERY';
        title = customTitle;
        priceLine = minOrd > 0
            ? 'FREE DELIVERY · Min. order ${_formatCurrency(minOrd)}'
            : 'FREE DELIVERY · No minimum order required';
        savingsBadge = cap > 0
            ? 'Up to ${_formatCurrency(cap)} delivery fee covered'
            : '100% Delivery Fee Waived';
        extraInfoLine = _selectedDeliveryMethods.join(' · ');
        description =
            '$customTitle. ${minOrd > 0 ? 'Valid on orders above ${_formatCurrency(minOrd)}. ' : ''}${cap > 0 ? 'Maximum delivery discount up to ${_formatCurrency(cap)}. ' : ''}Available via $_availableChannel.';
        break;

      case 'Happy Hour Promotion':
        final double orig = _origPrice > 0 ? _origPrice : 180.0;
        final double sav = _origPrice > 0 ? _calculatedSavings : orig * 0.20;
        final double offer = math.max(0.0, orig - sav);
        final double pct = orig > 0 ? (sav / orig) * 100.0 : 20.0;
        final String timeRange =
            '${_formatTime12h(_happyHourStart)} – ${_formatTime12h(_happyHourEnd)}';
        final String daysStr = _selectedHappyHourDays.join(', ');
        badge = 'HAPPY HOUR · $timeRange';
        title = 'Happy Hour · $item';
        priceLine =
            'Original ${_formatCurrency(orig)}  →  Happy Hour ${_formatCurrency(offer)}';
        savingsBadge =
            'Save ${_formatCurrency(sav)} (${_formatPercent(pct)} OFF)';
        extraInfoLine = 'Active: $daysStr · $timeRange';
        description =
            'Happy Hour special on $item for ${_formatCurrency(offer)} (was ${_formatCurrency(orig)}). Valid $daysStr from $timeRange.';
        break;

      case 'BOGO (Custom Schedule)':
        final int buyQ = _bogoBuyQty;
        final int freeQ = _bogoFreeQty;
        final double unitPrice = _origPrice > 0 ? _origPrice : 299.0;
        final double payable = unitPrice * buyQ;
        final String getItem = _freeItemNameController.text.trim().isNotEmpty
            ? _freeItemNameController.text.trim()
            : item;
        final String timeRange =
            '${_formatTime12h(_happyHourStart)} – ${_formatTime12h(_happyHourEnd)}';
        final String daysStr = _selectedHappyHourDays.join(', ');
        badge = 'BOGO · $timeRange';
        title = 'Buy $buyQ $item, Get $freeQ $getItem Free';
        priceLine = 'Pay ${_formatCurrency(payable)} · Get $freeQ $getItem Free';
        savingsBadge = 'Save ${_formatCurrency(unitPrice * freeQ)}';
        extraInfoLine = 'Schedule: $daysStr · $timeRange';
        description =
            'Buy $buyQ $item at ${_formatCurrency(payable)} and get $freeQ $getItem free! Active $daysStr ($timeRange).';
        break;
    }

    return {
      'badge': badge,
      'title': title,
      'priceLine': priceLine,
      'savingsBadge': savingsBadge,
      'extraInfoLine': extraInfoLine,
      'description': description,
      'primaryProduct': _selectedOfferType == 'Free Delivery'
          ? (_freeDeliveryTitleController.text.trim().isNotEmpty
              ? _freeDeliveryTitleController.text.trim()
              : 'Free Delivery')
          : item,
    };
  }

  void _handleSave() {
    final String? validationError = _validateCurrentOffer();
    if (validationError != null) {
      setState(() {
        _showValidationErrors = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(validationError),
          backgroundColor: _errorRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final preview = _buildPreviewContent();
    final expiryDt = DateTime(
      _selectedExpiryDate.year,
      _selectedExpiryDate.month,
      _selectedExpiryDate.day,
      _selectedExpiryTime.hour,
      _selectedExpiryTime.minute,
    );

    final int effectiveSwipes = _selectedOfferType == 'Buy 1 Get 1 Free'
        ? _maxRedemptions.clamp(1, _cfg.maxSwipeCount)
        : (int.tryParse(_swipeLimitController.text.trim()) ??
                _selectedSwipeLimit)
            .clamp(1, _cfg.maxSwipeCount);

    final String offerPriceFormatted = _selectedOfferType == 'Free Delivery'
        ? 'FREE DELIVERY'
        : _formatCurrency(_calculatedOfferPrice);
    final String origPriceFormatted = _selectedOfferType == 'Free Delivery'
        ? ''
        : _formatCurrency(_origPrice);

    String discountBadgeText = preview['savingsBadge'] ?? _selectedOfferLabel;
    if (_selectedOfferType == 'Flat off' ||
        _selectedOfferType == 'Flat off (Uber One)' ||
        _selectedOfferType == 'Percent off' ||
        _selectedOfferType == 'Percent off with Periodic Budget' ||
        _selectedOfferType == 'Menu Item Discount' ||
        _selectedOfferType == 'Happy Hour Promotion') {
      discountBadgeText =
          '${_formatPercent(_calculatedDiscountPercent)} OFF (Save ${_formatCurrency(_calculatedSavings)})';
    } else if (_selectedOfferType == 'Buy 1 Get 1 Free') {
      discountBadgeText = 'BUY $_bogoBuyQty GET $_bogoFreeQty FREE';
    } else if (_selectedOfferType == 'Free Item') {
      discountBadgeText =
          'FREE $_freeItemQty × ${_freeItemNameController.text.trim()}';
    } else if (_selectedOfferType == 'Free Delivery') {
      discountBadgeText = 'FREE DELIVERY';
    }

    final Map<String, dynamic> dealPayload = {
      'title': preview['title']!,
      'offerBadge': preview['badge']!,
      'offerPrice': offerPriceFormatted,
      'price': offerPriceFormatted,
      'originalPrice': origPriceFormatted,
      'discount': discountBadgeText,
      'discountAmount': _calculatedSavings.toStringAsFixed(2),
      'discountPercentage': _calculatedDiscountPercent.toStringAsFixed(1),
      'savingsAmount': _formatCurrency(_calculatedSavings),
      'offerType': _selectedOfferLabel,
      'offerTypeId': _activeOfferItem.id,
      'offerBaseType': _selectedOfferType,
      'currencySymbol': _cfg.currencySymbol,
      'discountMode': _discountMode,
      'buyProduct': preview['primaryProduct']!,
      'getProduct': _freeItemNameController.text.trim().isNotEmpty
          ? _freeItemNameController.text.trim()
          : _selectedOfferLabel,
      'freeItemQuantity': _freeItemQty,
      'minPurchaseQuantity': _minPurchaseQty,
      'requiredPurchaseQuantity': _bogoBuyQty,
      'freeQuantity': _bogoFreeQty,
      'maxRedemptions': _maxRedemptions,
      'minOrderValue': _minOrderValueController.text.trim(),
      'maxDeliveryCap': _maxDeliveryCapController.text.trim(),
      'deliveryMethods': _selectedDeliveryMethods.toList(),
      'periodicBudgetCap': _periodicBudgetController.text.trim(),
      'periodicBudgetPeriod': _periodicBudgetPeriod,
      'happyHourStart':
          '${_happyHourStart.hour.toString().padLeft(2, '0')}:${_happyHourStart.minute.toString().padLeft(2, '0')}',
      'happyHourEnd':
          '${_happyHourEnd.hour.toString().padLeft(2, '0')}:${_happyHourEnd.minute.toString().padLeft(2, '0')}',
      'happyHourDays': _selectedHappyHourDays.toList(),
      'extraDetail': preview['extraInfoLine'] ?? '',
      'description': preview['description']!,
      'availableThrough': _availableChannel,
      'dealExpiry': expiryDt.toIso8601String(),
      'dealExpiryDateTime': expiryDt.toIso8601String(),
      'dealSwipeLimit': effectiveSwipes,
      'maxSwipes': effectiveSwipes,
    };

    widget.onSaveDeal(dealPayload);
  }

  Widget _buildLabel(String text, {bool isRequired = true}) {
    return Text.rich(
      TextSpan(
        text: text,
        style: const TextStyle(
          fontFamily: 'Inter',
          color: Color(0xFF1E293B),
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
        children: [
          if (isRequired)
            const TextSpan(
              text: ' *',
              style: TextStyle(
                fontFamily: 'Inter',
                color: Color(0xFFEF4444),
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            )
          else
            const TextSpan(
              text: ' (optional)',
              style: TextStyle(
                fontFamily: 'Inter',
                color: Color(0xFF64748B),
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStepHeader({
    required String stepNumber,
    required String title,
    String? subtitle,
    bool showInfoIcon = false,
  }) {
    return Row(
      crossAxisAlignment:
          subtitle != null ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        if (_cfg.showStepNumbers) ...[
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: _accentPrimary,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              stepNumber,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      title,
                      style: const TextStyle(
                        color: Color(0xFF0F172A),
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (showInfoIcon) ...[
                    const SizedBox(width: 6),
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: Color(0xFF64748B),
                    ),
                  ],
                ],
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDynamicOfferChip(OfferTypeConfigItem offer) {
    final bool isSelected = _activeOfferItem.id == offer.id;
    final IconData icon = SetDealConfig.iconDataForKey(offer.iconKey);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () {
        setState(() {
          _selectedOfferId = offer.id;
          _showValidationErrors = false;
          if (offer.baseType == 'Menu Item Discount' &&
              _menuItemController.text.trim().isEmpty) {
            final first = _existingMenuCatalog.first;
            _selectedCatalogMenuItem = first.name;
            _menuItemController.text = first.name;
            if (_originalPriceController.text.trim().isEmpty) {
              _originalPriceController.text = first.price.toStringAsFixed(2);
            }
          }
        });
      },
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? _accentPrimary : const Color(0xFFF1F5F3),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? _accentPrimary : const Color(0xFFE4ECE8),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? Colors.white : const Color(0xFF1E293B),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                offer.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isSelected ? Colors.white : const Color(0xFF1E293B),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hintText,
    bool highlightBorder = false,
  }) {
    return SizedBox(
      height: 44,
      child: TextField(
        controller: controller,
        onChanged: (_) => setState(() {}),
        style: const TextStyle(
          color: Color(0xFF0F172A),
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: const TextStyle(
            color: Color(0xFF94A3B8),
            fontSize: 12.5,
          ),
          filled: true,
          fillColor: Colors.white,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(
              color: highlightBorder
                  ? _accentPrimary.withOpacity(0.65)
                  : _fieldBorder,
              width: 1.2,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(
              color: _accentPrimary,
              width: 1.6,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPrefixNumberField({
    required TextEditingController controller,
    required String prefixSymbol,
    String hintText = '0.00',
    bool isDecimal = true,
  }) {
    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _fieldBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 42,
            decoration: const BoxDecoration(
              color: Color(0xFFE9EEF0),
              borderRadius: BorderRadius.horizontal(
                left: Radius.circular(7),
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              prefixSymbol,
              style: const TextStyle(
                color: Color(0xFF334155),
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              keyboardType:
                  TextInputType.numberWithOptions(decimal: isDecimal),
              onChanged: (_) => setState(() {}),
              style: const TextStyle(
                color: Color(0xFF0F172A),
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
              decoration: InputDecoration(
                hintText: hintText,
                hintStyle: const TextStyle(
                  color: Color(0xFF94A3B8),
                  fontSize: 13,
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuantityStepperField({
    required String label,
    required TextEditingController controller,
    bool isRequired = true,
  }) {
    final int currentVal =
        (int.tryParse(controller.text.trim()) ?? 1).clamp(1, 999);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel(label, isRequired: isRequired),
        const SizedBox(height: 6),
        Container(
          height: 42,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _fieldBorder),
          ),
          child: Row(
            children: [
              InkWell(
                onTap: () {
                  if (currentVal > 1) {
                    setState(() {
                      controller.text = (currentVal - 1).toString();
                    });
                  }
                },
                child: Container(
                  width: 36,
                  height: 42,
                  decoration: const BoxDecoration(
                    color: Color(0xFFE9EEF0),
                    borderRadius: BorderRadius.horizontal(
                      left: Radius.circular(7),
                    ),
                  ),
                  child: const Icon(
                    Icons.remove,
                    size: 16,
                    color: Color(0xFF1E293B),
                  ),
                ),
              ),
              Expanded(
                child: TextField(
                  controller: controller,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(
                    color: Color(0xFF0F172A),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              InkWell(
                onTap: () {
                  setState(() {
                    controller.text = (currentVal + 1).toString();
                  });
                },
                child: Container(
                  width: 36,
                  height: 42,
                  decoration: const BoxDecoration(
                    color: Color(0xFFE9EEF0),
                    borderRadius: BorderRadius.horizontal(
                      right: Radius.circular(7),
                    ),
                  ),
                  child: const Icon(
                    Icons.add,
                    size: 16,
                    color: Color(0xFF1E293B),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCalculatedSummaryBox({
    required String title,
    required String primaryValue,
    required String secondaryBadge,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _summaryCardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _summaryCardBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: _accentPrimary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  primaryValue,
                  style: TextStyle(
                    color: _accentPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          if (secondaryBadge.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _accentPrimary,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                secondaryBadge,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDiscountTypeToggle() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel('Discount Type'),
        const SizedBox(height: 6),
        Row(
          children: [
            for (final mode in const ['Fixed Amount', 'Percentage']) ...[
              if (mode != 'Fixed Amount') const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () {
                    setState(() {
                      _discountMode = mode;
                    });
                  },
                  child: Container(
                    height: 38,
                    decoration: BoxDecoration(
                      color: _discountMode == mode
                          ? _accentPrimary
                          : Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _discountMode == mode
                            ? _accentPrimary
                            : _fieldBorder,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      mode == 'Fixed Amount'
                          ? 'Fixed Amount (${_cfg.currencySymbol})'
                          : 'Percentage (%)',
                      style: TextStyle(
                        color: _discountMode == mode
                            ? Colors.white
                            : const Color(0xFF1E293B),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildHappyHourScheduleSection({String sectionLabel = 'Happy Hour'}) {
    final bool validTime = _isHappyHourTimeValid;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildLabel('$sectionLabel Start Time'),
                  const SizedBox(height: 6),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: _happyHourStart,
                      );
                      if (picked != null) {
                        setState(() {
                          _happyHourStart = picked;
                        });
                      }
                    },
                    child: Container(
                      height: 42,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _fieldBorder),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.wb_twilight_rounded,
                            size: 16,
                            color: _accentPrimary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _formatTime12h(_happyHourStart),
                              style: const TextStyle(
                                color: Color(0xFF0F172A),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.keyboard_arrow_down,
                            size: 18,
                            color: Color(0xFF475569),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildLabel('$sectionLabel End Time'),
                  const SizedBox(height: 6),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: _happyHourEnd,
                      );
                      if (picked != null) {
                        setState(() {
                          _happyHourEnd = picked;
                        });
                      }
                    },
                    child: Container(
                      height: 42,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: validTime ? _fieldBorder : _errorRed,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.nights_stay_outlined,
                            size: 16,
                            color: validTime ? _accentPrimary : _errorRed,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _formatTime12h(_happyHourEnd),
                              style: TextStyle(
                                color: validTime
                                    ? const Color(0xFF0F172A)
                                    : _errorRed,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.keyboard_arrow_down,
                            size: 18,
                            color: Color(0xFF475569),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (!validTime) ...[
          const SizedBox(height: 6),
          const Text(
            'End time must be later than start time.',
            style: TextStyle(
              color: _errorRed,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 12),
        _buildLabel('Applicable Days'),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: _allDaysOfWeek.map((day) {
            final bool isSelected = _selectedHappyHourDays.contains(day);
            return InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                setState(() {
                  if (isSelected && _selectedHappyHourDays.length > 1) {
                    _selectedHappyHourDays.remove(day);
                  } else {
                    _selectedHappyHourDays.add(day);
                  }
                });
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                decoration: BoxDecoration(
                  color: isSelected ? _accentPrimary : Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isSelected ? _accentPrimary : _fieldBorder,
                  ),
                ),
                child: Text(
                  day,
                  style: TextStyle(
                    color: isSelected ? Colors.white : const Color(0xFF1E293B),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: validTime ? _summaryCardBg : const Color(0xFFFEF2F2),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: validTime ? _summaryCardBorder : const Color(0xFFFECACA),
            ),
          ),
          child: Row(
            children: [
              Icon(
                validTime ? Icons.schedule_rounded : Icons.error_outline,
                size: 16,
                color: validTime ? _accentPrimary : _errorRed,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  validTime
                      ? 'Active Schedule: ${_selectedHappyHourDays.join(', ')} · ${_formatTime12h(_happyHourStart)} – ${_formatTime12h(_happyHourEnd)}'
                      : 'Invalid Schedule: End time must be after ${_formatTime12h(_happyHourStart)}',
                  style: TextStyle(
                    color: validTime ? _accentPrimary : _errorRed,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return _buildDealCreationModalBody(context);
  }
}
