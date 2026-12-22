import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:hnf_shop_and_save/hnf_shop_and_save.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'deal_subscription_service.dart';

/// Connects Red Cherry's 100-free-swipes / £2.00-per-month Deal Swipes Pass
/// (`DealSubscriptionService`) with the HNF Rewards Subscription wallet.
///
/// Strict bucket isolation rules:
/// 1. When `Future cashback → Normal Wallet` is selected (`autoSubscribeEnabled == false`),
///    new cashback stays 100% in Normal Wallet and NEVER appears in or funds Subscription.
/// 2. When `Future cashback → Subscription` is selected (`autoSubscribeEnabled == true`),
///    ONLY new cashback earned for Subscription accumulates in the Subscription wallet
///    (existing Normal Wallet balance is never touched).
/// 3. Once 100 free deal swipes finish (`freeSwipesUsed >= 100`), every £2.00 (`200p`)
///    collected in the Subscription wallet automatically activates 1 full month (+30 days),
///    and every next £2.00 collected automatically stacks another month (+30 days).
class RedCherrySubscriptionCashbackBridge implements HnfHostSubscriptionBridge {
  RedCherrySubscriptionCashbackBridge._() {
    DealSubscriptionService.instance.statusNotifier
        .addListener(_onDealSubscriptionChanged);
  }

  static final RedCherrySubscriptionCashbackBridge instance =
      RedCherrySubscriptionCashbackBridge._();

  static const int monthlyPricePence = 200; // £2.00 / month
  static const String _prefsPrefix = 'rc_sub_cashback_bridge_v2_';

  final ValueNotifier<HnfHostSubscriptionSnapshot> _statusNotifier =
      ValueNotifier<HnfHostSubscriptionSnapshot>(
    const HnfHostSubscriptionSnapshot(),
  );

  /// Emits a celebratory message whenever Subscription cashback auto-subscribes
  /// or stacks another month so the host app can immediately display a banner.
  final ValueNotifier<String?> bannerNotifier = ValueNotifier<String?>(null);

  @override
  ValueListenable<HnfHostSubscriptionSnapshot> get statusListenable =>
      _statusNotifier;

  VoidCallback? _openPassSheetCallback;

  @override
  VoidCallback? get onOpenPassSheet => _openPassSheetCallback;

  void setOpenPassSheetHandler(VoidCallback? handler) {
    _openPassSheetCallback = handler;
  }

  HnfRewardsController? _attachedController;
  String _loadedUserKey = '';
  bool _autoSubscribeEnabled = false; // Normal Wallet by default until user opts in
  int? _normalWalletBaselinePence; // Protects pre-existing Normal Wallet balance
  int _consumedSubSavingsPence = 0;
  int _monthsFundedByCashback = 0;
  int _totalCashbackAppliedPence = 0;
  List<HnfHostSubscriptionEvent> _events = const [];
  bool _isRedeeming = false;
  bool _isRoutingDelta = false;

  Future<void> _ensureLoadedForCurrentUser() async {
    final userKey = DealSubscriptionService.instance.currentStatus.userKey;
    final effectiveKey = userKey.isNotEmpty ? userKey : 'guest';
    if (_loadedUserKey == effectiveKey) return;
    _loadedUserKey = effectiveKey;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_prefsPrefix$effectiveKey');
      if (raw != null && raw.isNotEmpty) {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        _autoSubscribeEnabled = map['autoSubscribeEnabled'] == true;
        _normalWalletBaselinePence =
            (map['normalWalletBaselinePence'] as num?)?.toInt();
        _consumedSubSavingsPence =
            (map['consumedSubSavingsPence'] as num?)?.toInt() ?? 0;
        _monthsFundedByCashback =
            (map['monthsFundedByCashback'] as num?)?.toInt() ?? 0;
        _totalCashbackAppliedPence =
            (map['totalCashbackAppliedPence'] as num?)?.toInt() ?? 0;
        final rawEvents = map['events'] as List<dynamic>? ?? const [];
        _events = rawEvents
            .whereType<Map<String, dynamic>>()
            .map(HnfHostSubscriptionEvent.fromJson)
            .toList();
      } else {
        _autoSubscribeEnabled = false;
        _normalWalletBaselinePence = null;
        _consumedSubSavingsPence = 0;
        _monthsFundedByCashback = 0;
        _totalCashbackAppliedPence = 0;
        _events = const [];
      }
    } catch (e) {
      debugPrint('RedCherrySubscriptionCashbackBridge load error: $e');
    }
    _emitSnapshot();
  }

  Future<void> _persistState() async {
    if (_loadedUserKey.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_prefsPrefix$_loadedUserKey',
        jsonEncode({
          'autoSubscribeEnabled': _autoSubscribeEnabled,
          'normalWalletBaselinePence': _normalWalletBaselinePence,
          'consumedSubSavingsPence': _consumedSubSavingsPence,
          'monthsFundedByCashback': _monthsFundedByCashback,
          'totalCashbackAppliedPence': _totalCashbackAppliedPence,
          'events': _events.take(30).map((e) => e.toJson()).toList(),
        }),
      );
    } catch (e) {
      debugPrint('RedCherrySubscriptionCashbackBridge save error: $e');
    }
  }

  /// Strict bucket isolation: ONLY counts unapplied Subscription wallet balance
  /// (`subscription_savings`). Never includes `available_cashback` (Normal Wallet).
  int _computeSubscriptionWalletPence() {
    final ctrl = _attachedController;
    if (ctrl == null) return 0;
    final w = ctrl.wallet;
    if (_consumedSubSavingsPence > w.subscriptionSavingsPence &&
        w.subscriptionSavingsPence == 0) {
      _consumedSubSavingsPence = 0;
    }
    return math.max(0, w.subscriptionSavingsPence - _consumedSubSavingsPence);
  }

  void _emitSnapshot() {
    final sub = DealSubscriptionService.instance.currentStatus;
    _statusNotifier.value = HnfHostSubscriptionSnapshot(
      planName: 'Unlimited Deal Swipes Pass',
      freeSwipesUsed: sub.freeSwipesUsed,
      freeSwipeLimit: sub.freeLimit,
      isSubscribed: sub.hasValidActiveSubscription,
      daysRemaining: sub.daysRemaining,
      expiresAt: sub.subscriptionExpiresAt,
      monthlyPricePence: monthlyPricePence,
      autoSubscribeEnabled: _autoSubscribeEnabled,
      eligibleCashbackPence: _computeSubscriptionWalletPence(),
      monthsFundedByCashback: _monthsFundedByCashback,
      totalCashbackAppliedPence: _totalCashbackAppliedPence,
      isProcessing: _isRedeeming,
      events: List.unmodifiable(_events),
    );
  }

  void _onDealSubscriptionChanged() {
    unawaited(_handleStatusOrWalletUpdate());
  }

  Future<void> _handleStatusOrWalletUpdate() async {
    await _ensureLoadedForCurrentUser();
    await _routeNewCashbackIfNeeded();
    _emitSnapshot();
    await _checkAndAutoSubscribeIfEligible();
  }

  /// Compatibility helper for when `Future cashback → Subscription` is active
  /// on a live server that has not yet deployed native `red-cherry` subscription
  /// routing: detects ONLY newly earned cashback above `_normalWalletBaselinePence`
  /// and moves that exact new delta into `subscription_savings`, leaving pre-existing
  /// Normal Wallet funds 100% untouched.
  Future<void> _routeNewCashbackIfNeeded() async {
    if (!_autoSubscribeEnabled || _isRoutingDelta || _isRedeeming) return;
    final ctrl = _attachedController;
    if (ctrl == null || !ctrl.isLiveConnected) return;

    final int currentNormal = ctrl.wallet.availableCashbackPence;
    if (_normalWalletBaselinePence == null) {
      _normalWalletBaselinePence = currentNormal;
      await _persistState();
      return;
    }
    if (currentNormal < _normalWalletBaselinePence!) {
      // Customer spent or withdrew from Normal Wallet -> update baseline downward
      _normalWalletBaselinePence = currentNormal;
      await _persistState();
      return;
    }
    final int newDelta = currentNormal - _normalWalletBaselinePence!;
    if (newDelta <= 0) return;

    _isRoutingDelta = true;
    try {
      final res = await ctrl.transferWalletBucket(
        fromBucket: 'available_cashback',
        toBucket: 'subscription_savings',
        amountPence: newDelta,
        note: 'Routed new cashback to Subscription wallet',
      );
      if (res.ok) {
        _normalWalletBaselinePence = ctrl.wallet.availableCashbackPence;
        await _persistState();
      }
    } finally {
      _isRoutingDelta = false;
    }
  }

  @override
  Future<void> onWalletSynced(Object controller) async {
    if (controller is HnfRewardsController) {
      _attachedController = controller;
      await _ensureLoadedForCurrentUser();
      // Respect server-persisted subscription destination if already saved there
      if (controller.walletOverview.destination ==
              HnfCashbackDestination.subscription &&
          !_autoSubscribeEnabled) {
        _autoSubscribeEnabled = true;
        _normalWalletBaselinePence ??= controller.wallet.availableCashbackPence;
        await _persistState();
      }
    } else {
      await _ensureLoadedForCurrentUser();
    }
    await _routeNewCashbackIfNeeded();
    _emitSnapshot();
    await _checkAndAutoSubscribeIfEligible();
  }

  @override
  Future<void> setAutoSubscribeEnabled(bool enabled) async {
    await _ensureLoadedForCurrentUser();
    _autoSubscribeEnabled = enabled;
    if (enabled) {
      // Snapshot current Normal Wallet balance so existing cash is NEVER touched
      _normalWalletBaselinePence =
          _attachedController?.wallet.availableCashbackPence;
    } else {
      _normalWalletBaselinePence = null;
    }
    await _persistState();
    _emitSnapshot();
    if (enabled) {
      await _checkAndAutoSubscribeIfEligible();
    }
  }

  /// Automatically activates 1 month (or stacks additional months) whenever:
  /// - `Future cashback → Subscription` is enabled, AND
  /// - User has finished their 100 free swipes (or already has a cashback-funded
  ///   subscription cycle running), AND
  /// - Collected Subscription wallet cashback >= £2.00 (200p).
  Future<void> _checkAndAutoSubscribeIfEligible() async {
    if (_isRedeeming || !_autoSubscribeEnabled) return;
    final ctrl = _attachedController;
    if (ctrl == null) return;

    final sub = DealSubscriptionService.instance.currentStatus;
    final bool eligibleStage =
        sub.freeSwipesUsed >= sub.freeLimit || _monthsFundedByCashback > 0;
    if (!eligibleStage) return;

    final int subWalletPence = _computeSubscriptionWalletPence();
    final int wholeMonths = subWalletPence ~/ monthlyPricePence;
    if (wholeMonths < 1) return;

    await _applyCashbackMonths(
      months: wholeMonths,
      isAuto: true,
    );
  }

  @override
  Future<({bool ok, String message})> redeemMonthNow() async {
    await _ensureLoadedForCurrentUser();
    final ctrl = _attachedController;
    if (ctrl == null) {
      return (
        ok: false,
        message: 'Wallet is still loading. Please try again in a moment.',
      );
    }
    final int subWalletPence = _computeSubscriptionWalletPence();
    if (subWalletPence < monthlyPricePence) {
      final need = (monthlyPricePence - subWalletPence) / 100.0;
      return (
        ok: false,
        message:
            'Collect £${need.toStringAsFixed(2)} more in your Subscription wallet to activate 1 month.',
      );
    }
    return _applyCashbackMonths(months: 1, isAuto: false);
  }

  Future<({bool ok, String message})> _applyCashbackMonths({
    required int months,
    required bool isAuto,
  }) async {
    if (_isRedeeming) {
      return (ok: false, message: 'Subscription renewal is already in progress.');
    }
    final ctrl = _attachedController;
    if (ctrl == null) {
      return (ok: false, message: 'Wallet controller not ready.');
    }

    final int totalCostPence = months * monthlyPricePence;
    final int subWalletPence = _computeSubscriptionWalletPence();
    if (subWalletPence < totalCostPence) {
      return (
        ok: false,
        message: 'Insufficient Subscription wallet cashback.',
      );
    }

    _isRedeeming = true;
    _emitSnapshot();

    try {
      final bool wasAlreadySubscribed = DealSubscriptionService
          .instance.currentStatus.hasValidActiveSubscription;
      final String idemKey =
          'rc-sub-$_loadedUserKey-${months}m-${DateTime.now().millisecondsSinceEpoch}';

      // 1. Debit ONLY Subscription wallet (never Normal Wallet)
      final renewRes = await ctrl.applyAppSubscriptionAutoRenew(
        months: months,
        unitPricePence: monthlyPricePence,
        planName: 'Unlimited Deal Swipes Pass',
        idempotencyKey: idemKey,
      );

      if (!renewRes.ok) {
        if (renewRes.notSupported) {
          // Funds are already isolated inside `subscription_savings`; mark these
          // pence consumed locally until `/subscriptions/app-auto-renew` is deployed.
          _consumedSubSavingsPence += totalCostPence;
          await _persistState();
        } else {
          return (
            ok: false,
            message: renewRes.error ??
                'Unable to apply £${(totalCostPence / 100).toStringAsFixed(2)} Subscription cashback right now.',
          );
        }
      }

      // 2. Activate / stack +30 days per £2.00 in Red Cherry's subscription service
      DealSubscriptionStatus latest =
          DealSubscriptionService.instance.currentStatus;
      for (int i = 0; i < months; i++) {
        latest = await DealSubscriptionService.instance.subscribeOneMonth(
          paymentMethod: isAuto ? 'hnf_cashback_auto' : 'hnf_cashback_manual',
          paymentReference: '${idemKey}_m${i + 1}',
        );
      }

      // 3. Record cashback subscription event & notify user immediately
      final now = DateTime.now();
      final String amountText = '£${(totalCostPence / 100).toStringAsFixed(2)}';
      final String monthsLabel = '$months month${months > 1 ? 's' : ''}';
      final String title = wasAlreadySubscribed
          ? '${isAuto ? 'Auto-extended' : 'Extended'} +$monthsLabel via Subscription cashback'
          : '${isAuto ? 'Auto-subscribed' : 'Subscribed'} $monthsLabel via Subscription cashback';

      _monthsFundedByCashback += months;
      _totalCashbackAppliedPence += totalCostPence;
      _events = [
        HnfHostSubscriptionEvent(
          id: idemKey,
          title: title,
          monthsAdded: months,
          amountPence: totalCostPence,
          createdAt: now,
          newExpiryDate: latest.subscriptionExpiresAt,
        ),
        ..._events,
      ].take(30).toList();
      await _persistState();

      final String expiryHint = latest.subscriptionExpiresAt != null
          ? ' (${latest.daysRemaining} days left)'
          : '';
      final String msg = wasAlreadySubscribed
          ? 'Subscription extended by +$monthsLabel using $amountText cashback$expiryHint!'
          : 'Unlimited Deal Swipes Pass activated for $monthsLabel using $amountText cashback$expiryHint!';

      bannerNotifier.value = msg;
      return (ok: true, message: msg);
    } catch (e) {
      debugPrint('RedCherrySubscriptionCashbackBridge redeem error: $e');
      return (ok: false, message: 'Subscription renewal failed: $e');
    } finally {
      _isRedeeming = false;
      _emitSnapshot();
    }
  }

  void clearSession() {
    _attachedController = null;
    _loadedUserKey = '';
    _autoSubscribeEnabled = false;
    _normalWalletBaselinePence = null;
    _consumedSubSavingsPence = 0;
    _monthsFundedByCashback = 0;
    _totalCashbackAppliedPence = 0;
    _events = const [];
    _isRedeeming = false;
    _isRoutingDelta = false;
    bannerNotifier.value = null;
    _emitSnapshot();
  }
}
