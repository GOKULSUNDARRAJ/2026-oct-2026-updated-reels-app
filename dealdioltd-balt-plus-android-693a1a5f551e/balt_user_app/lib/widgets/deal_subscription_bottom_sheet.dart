import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hnf_shop_and_save/hnf_shop_and_save.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/deal_subscription_service.dart';
import '../services/deep_link_service.dart';
import '../services/monetization_service.dart';
import '../services/red_cherry_rewards_launcher.dart';
import '../services/red_cherry_subscription_cashback_bridge.dart';

/// Shows the One-Tap £2.00/month Unlimited Deal Swipes Pass sheet (RevenueCat + Stripe
/// + automatic £2.00 cashback subscription renewal).
/// Returns `true` if the user newly activated a subscription during this session.
Future<bool> showDealSubscriptionBottomSheet(
  BuildContext context, {
  bool triggeredByLimit = false,
}) async {
  DealSubscriptionService.instance.refreshFromServer();
  MonetizationService.instance.fetchConfig(forceRefresh: true);
  unawaited(RedCherryRewardsLauncher.prewarmWalletForAutoSubscribe());

  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _DealSubscriptionBottomSheet(
      triggeredByLimit: triggeredByLimit,
    ),
  );
  return result == true;
}

class _DealSubscriptionBottomSheet extends StatefulWidget {
  final bool triggeredByLimit;

  const _DealSubscriptionBottomSheet({required this.triggeredByLimit});

  @override
  State<_DealSubscriptionBottomSheet> createState() =>
      _DealSubscriptionBottomSheetState();
}

class _DealSubscriptionBottomSheetState
    extends State<_DealSubscriptionBottomSheet> with WidgetsBindingObserver {
  bool _isSubscribing = false;
  bool _isRedeemingCashback = false;
  bool _isRestoring = false;
  bool _isCancelling = false;
  bool _isVerifyingReturn = false;
  String? _pendingSessionId;
  StreamSubscription<StripeReturnEvent>? _deepLinkSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Listen for baltreels://stripe-return deep link from Chrome Custom Tabs / Safari Sheet
    _deepLinkSub = DeepLinkService.instance.stripeReturnStream.listen(
      _onStripeDeepLinkReturn,
    );

    // Check if an unhandled Stripe return event or pending session already exists
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final pendingEvent = DeepLinkService.instance.consumePendingStripeEvent();
      if (pendingEvent != null) {
        await _onStripeDeepLinkReturn(pendingEvent);
        return;
      }
      final savedSession =
          await MonetizationService.instance.loadPendingStripeSessionId();
      if (savedSession != null && savedSession.isNotEmpty) {
        _pendingSessionId = savedSession;
        await _verifyPendingStripeSession(silentIfUnpaid: true);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _deepLinkSub?.cancel();
    super.dispose();
  }

  /// Automatically verifies `_pendingSessionId` when user returns to the app
  /// (covers manual swipe-close of Chrome Custom Tabs / SFSafariViewController after paying).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _pendingSessionId != null &&
        _pendingSessionId!.isNotEmpty) {
      _verifyPendingStripeSession(silentIfUnpaid: true);
    }
  }

  Future<void> _onStripeDeepLinkReturn(StripeReturnEvent event) async {
    if (!mounted || event.isGiftCard) return;
    if (!event.isSuccess) {
      _pendingSessionId = null;
      await MonetizationService.instance.clearPendingStripeSession();
      if (mounted) {
        setState(() {
          _isSubscribing = false;
          _isVerifyingReturn = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Color(0xFF334155),
            behavior: SnackBarBehavior.floating,
            content: Text('Checkout cancelled — no payment was taken.'),
          ),
        );
      }
      return;
    }

    final sid = event.sessionId.isNotEmpty
        ? event.sessionId
        : (_pendingSessionId ?? '');
    if (sid.isNotEmpty) {
      _pendingSessionId = sid;
      await _verifyPendingStripeSession(silentIfUnpaid: false);
    }
  }

  Future<void> _verifyPendingStripeSession({
    required bool silentIfUnpaid,
  }) async {
    final sid = _pendingSessionId;
    if (sid == null || sid.isEmpty || _isVerifyingReturn) return;

    if (mounted) {
      setState(() => _isVerifyingReturn = true);
    }

    try {
      final verified = await MonetizationService.instance.verifyStripeSession(
        sid,
      );
      if (!mounted) return;
      if (verified) {
        _pendingSessionId = null;
        _showActivatedSuccessAndClose();
      } else if (!silentIfUnpaid) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Color(0xFFD97706),
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Payment still confirming — please wait a moment and tap Restore Purchases if needed.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isVerifyingReturn = false;
          _isSubscribing = false;
        });
      }
    }
  }

  void _showActivatedSuccessAndClose({
    String message =
        'Unlimited Deal Swipes Pass active (£2.00/month)! All deal details unlocked.',
  }) {
    HapticFeedback.heavyImpact();
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop(true);
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF0B6638),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Row(
          children: [
            const Icon(Icons.verified_rounded, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return '';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final local = dt.toLocal();
    return '${local.day.toString().padLeft(2, '0')} ${months[local.month - 1]} ${local.year}';
  }

  String _providerLabel(DealSubscriptionStatus status) {
    final method = (status.paymentMethod ?? '').toLowerCase();
    final provider = (status.paymentProvider ?? '').toLowerCase();
    if (method.contains('apple')) return 'Apple App Store';
    if (method.contains('google') &&
        (provider.contains('revenuecat') || method.contains('revenuecat'))) {
      return 'Google Play';
    }
    if (provider.contains('stripe') || method.contains('stripe')) {
      return 'Stripe Express';
    }
    if (provider.contains('revenuecat')) return 'App Store / Play';
    if (method == 'admin_granted') return 'Complimentary Pass';
    return 'Active Pass';
  }

  Future<void> _showUpdateAppForPaymentDialog({
    String storeUrl = '',
    bool hasNewerBuild = false,
  }) async {
    if (!mounted) return;
    final cleanUrl = storeUrl.trim();
    final hasStoreLink = cleanUrl.startsWith('http://') ||
        cleanUrl.startsWith('https://');

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        contentPadding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFEF0028), Color(0xFFFF3355)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFEF0028).withValues(alpha: 0.25),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Icon(
                Icons.system_update_rounded,
                color: Colors.white,
                size: 30,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Update App to Subscribe',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFF0F172A),
                fontSize: 18.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              hasNewerBuild
                  ? 'A newer version of RedCherry is available with in-app payments enabled. Please update the app to subscribe to the Unlimited Deal Swipes Pass (£2.00/month).'
                  : 'Please update RedCherry to the latest version to complete your subscription. In-app payments are coming in the next release.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF475569),
                fontSize: 13.5,
                height: 1.45,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 20),
            if (hasStoreLink) ...[
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    Navigator.of(ctx).pop();
                    final uri = Uri.tryParse(cleanUrl);
                    if (uri != null) {
                      await launchUrl(
                        uri,
                        mode: LaunchMode.externalApplication,
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFEF0028),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.download_rounded, size: 19),
                  label: const Text(
                    'Update App',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 40,
                child: TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text(
                    'Maybe Later',
                    style: TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ] else ...[
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFEF0028),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Got It',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _handleOneTapSubscribe() async {
    if (_isSubscribing || _isVerifyingReturn) return;
    HapticFeedback.mediumImpact();
    setState(() => _isSubscribing = true);
    try {
      final result =
          await MonetizationService.instance.startOneTapSubscription();
      if (!mounted) return;

      switch (result.type) {
        case OneTapOutcomeType.activated:
          _showActivatedSuccessAndClose(
            message: result.message ??
                'Unlimited Deal Swipes Pass active (£2.00/month)! All deal details unlocked.',
          );
          break;
        case OneTapOutcomeType.launchedStripeBrowser:
          _pendingSessionId = result.sessionId;
          // Keep UI ready for automatic deep-link or lifecycle resume verification
          setState(() => _isSubscribing = false);
          break;
        case OneTapOutcomeType.requiresAppUpdate:
          setState(() => _isSubscribing = false);
          await _showUpdateAppForPaymentDialog(
            storeUrl: result.storeUrl ?? '',
            hasNewerBuild: result.hasNewerBuild,
          );
          break;
        case OneTapOutcomeType.cancelled:
          setState(() => _isSubscribing = false);
          break;
        case OneTapOutcomeType.error:
          setState(() => _isSubscribing = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: const Color(0xFFDC2626),
              behavior: SnackBarBehavior.floating,
              content: Text(
                result.message ?? 'Subscription could not be started.',
              ),
            ),
          );
          break;
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubscribing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
            content: Text('Subscription failed: $e'),
          ),
        );
      }
    }
  }

  Future<void> _handleRestorePurchases() async {
    if (_isRestoring || _isSubscribing) return;
    HapticFeedback.selectionClick();
    setState(() => _isRestoring = true);
    try {
      final res = await MonetizationService.instance.restorePurchases();
      if (!mounted) return;
      if (res.type == OneTapOutcomeType.activated) {
        _showActivatedSuccessAndClose(
          message: res.message ?? 'Your Unlimited Deal Swipes Pass is restored!',
        );
      } else if (res.type == OneTapOutcomeType.requiresAppUpdate) {
        await _showUpdateAppForPaymentDialog(
          storeUrl: res.storeUrl ?? '',
          hasNewerBuild: res.hasNewerBuild,
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF334155),
            behavior: SnackBarBehavior.floating,
            content: Text(
              res.message ?? 'No active subscription found to restore.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isRestoring = false);
    }
  }

  Future<void> _handleCancelSubscription(DealSubscriptionStatus status) async {
    if (_isCancelling) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Cancel Auto-Renewal?',
          style: TextStyle(
            color: Color(0xFF0F172A),
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
        content: Text(
          status.subscriptionExpiresAt != null
              ? 'Future £2.00/month charges will stop immediately. You will keep unlimited deal swipes until ${_formatDate(status.subscriptionExpiresAt)}.'
              : 'Future £2.00/month charges will stop immediately while you keep access until the end of your current period.',
          style: const TextStyle(
            color: Color(0xFF475569),
            fontSize: 13.5,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(
              'Keep Pass',
              style: TextStyle(
                color: Color(0xFF64748B),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Cancel Renewal',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() => _isCancelling = true);
    try {
      final res = await MonetizationService.instance.cancelSubscription();
      if (!mounted) return;
      if (res.requiresStoreManagement &&
          res.manageUrl != null &&
          res.manageUrl!.isNotEmpty) {
        await launchUrl(
          Uri.parse(res.manageUrl!),
          mode: LaunchMode.externalApplication,
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor:
              res.success ? const Color(0xFF0F172A) : const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
          content: Text(res.message),
        ),
      );
    } finally {
      if (mounted) setState(() => _isCancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return ValueListenableBuilder<DealSubscriptionStatus>(
      valueListenable: DealSubscriptionService.instance.statusNotifier,
      builder: (context, status, _) {
        final bool isActive = status.hasValidActiveSubscription;

        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: EdgeInsets.fromLTRB(20, 12, 20, bottomInset + 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Drag handle
                Center(
                  child: Container(
                    width: 44,
                    height: 5,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                if (isActive) ...[
                  _buildActiveSubscriptionView(status),
                ] else if (status.isFreeMode) ...[
                  _buildFreeModeView(status),
                ] else ...[
                  _buildUpgradePaywallView(status),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildActiveSubscriptionView(DealSubscriptionStatus status) {
    final expiryStr = _formatDate(status.subscriptionExpiresAt);
    final providerText = _providerLabel(status);
    final bool autoRenewOn = status.autoRenew;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF065F46), Color(0xFF047857)],
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.workspace_premium_rounded,
                          color: Color(0xFFFDE047),
                          size: 15,
                        ),
                        SizedBox(width: 5),
                        Text(
                          'UNLIMITED PASS ACTIVE',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  const Text(
                    '£2.00 / mo',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text(
                'Unlimited Deal Swipes',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                expiryStr.isNotEmpty
                    ? (autoRenewOn
                        ? 'Renews on $expiryStr (${status.daysRemaining} day${status.daysRemaining == 1 ? '' : 's'} remaining)'
                        : 'Auto-renew off · Access until $expiryStr (${status.daysRemaining} day${status.daysRemaining == 1 ? '' : 's'} left)')
                    : 'Active monthly unlimited deal pass',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.88),
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.swipe_rounded,
                        color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    Text(
                      'Total deals swiped: ${status.totalDealSwipes}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        providerText,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _buildPerkRow(
          Icons.all_inclusive_rounded,
          'Unlimited deal swipes across all reels & posts',
        ),
        const SizedBox(height: 10),
        _buildPerkRow(
          Icons.visibility_rounded,
          'Full deal prices, discounts & details unlocked',
        ),
        if (MonetizationService.instance.isRewardsEnabled) ...[
          const SizedBox(height: 14),
          _buildCashbackAutoSubscribeCard(status, isActiveView: true),
        ],
        const SizedBox(height: 18),
        ElevatedButton(
          onPressed: () => Navigator.of(context).pop(false),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF0F172A),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            elevation: 0,
          ),
          child: const Text(
            'Done',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
        ),
        if (autoRenewOn && status.paymentMethod != 'admin_granted') ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed:
                _isCancelling ? null : () => _handleCancelSubscription(status),
            child: _isCancelling
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFFDC2626),
                    ),
                  )
                : const Text(
                    'Cancel Subscription (Stop Auto-Renew)',
                    style: TextStyle(
                      color: Color(0xFFDC2626),
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        ],
      ],
    );
  }

  Widget _buildFreeModeView(DealSubscriptionStatus status) {
    final bool showTrialProgress = status.freeSwipesTrialEnabled;
    final int trialLimit = status.effectiveTrialLimit;
    final int usedDisplay = status.freeSwipesUsed.clamp(0, trialLimit);
    final int remaining = status.remainingFreeSwipes;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF065F46), Color(0xFF047857)],
            ),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.all_inclusive_rounded,
                          color: Color(0xFFA7F3D0),
                          size: 15,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          showTrialProgress && remaining > 0
                              ? '$remaining/$trialLimit FREE TRIAL · FREE MODE'
                              : 'FREE MODE ACTIVE',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  const Text(
                    'FREE',
                    style: TextStyle(
                      color: Color(0xFFA7F3D0),
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text(
                'Unlimited Free\nDeal Swipes',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 23,
                  fontWeight: FontWeight.w900,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                showTrialProgress
                    ? 'Free Mode is active! Enjoy your +$trialLimit free swipes and continue swiping unlimited deals for free afterwards — no subscription required.'
                    : 'Free Mode is currently active. Swipe unlimited deals across every shop with full offer details unlocked — no payment needed.',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.88),
                  fontSize: 13,
                  height: 1.38,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.swipe_rounded,
                        color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    Text(
                      showTrialProgress
                          ? 'Free swipes used: $usedDisplay/$trialLimit · Total: ${status.totalDealSwipes}'
                          : 'Total deals swiped: ${status.totalDealSwipes}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _buildPerkRow(
          Icons.all_inclusive_rounded,
          'Unlimited deal swipes on all reels & posts for free',
        ),
        const SizedBox(height: 10),
        _buildPerkRow(
          Icons.lock_open_rounded,
          'All offer prices, discounts & shop details unlocked',
        ),
        const SizedBox(height: 10),
        _buildPerkRow(
          Icons.credit_card_off_rounded,
          'Subscription & Stripe payments disabled while Free Mode is active',
        ),
        const SizedBox(height: 18),
        ElevatedButton(
          onPressed: () => Navigator.of(context).pop(false),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF0F172A),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            elevation: 0,
          ),
          child: const Text(
            'Start Swiping Free',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }

  Widget _buildUpgradePaywallView(DealSubscriptionStatus status) {
    final bool trialEnabled = status.freeSwipesTrialEnabled;
    final int trialLimit = status.effectiveTrialLimit;
    final bool isLimitHit = status.isLocked || widget.triggeredByLimit;
    final int usedDisplay = status.freeSwipesUsed.clamp(0, trialLimit);
    final int remaining = status.remainingFreeSwipes;
    final bool isBusy = _isSubscribing || _isVerifyingReturn;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top Hero Card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF1E1B4B), Color(0xFF3B134C), Color(0xFF99001A)],
            ),
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFEF0028).withValues(alpha: 0.22),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: isLimitHit
                          ? const Color(0xFFEF4444).withValues(alpha: 0.25)
                          : const Color(0xFFF59E0B).withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isLimitHit
                            ? const Color(0xFFFCA5A5)
                            : const Color(0xFFFDE68A),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isLimitHit
                              ? Icons.lock_rounded
                              : Icons.local_fire_department_rounded,
                          color: Colors.white,
                          size: 13,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          !trialEnabled
                              ? 'PAID MODE ACTIVE'
                              : (isLimitHit
                                  ? '$usedDisplay/$trialLimit FREE SWIPES USED'
                                  : '$remaining OF $trialLimit FREE SWIPES LEFT'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  const Icon(
                    Icons.workspace_premium_rounded,
                    color: Color(0xFFFACC15),
                    size: 26,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                isLimitHit
                    ? 'Unlock Unlimited\nDeal Swipes!'
                    : 'Go Unlimited with\nDeal Swipes Pass',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 23,
                  fontWeight: FontWeight.w900,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                !trialEnabled
                    ? 'Paid Mode is currently active. Subscribe for £2.00/month to unlock full deal details & swipe unlimited deals across every shop.'
                    : (isLimitHit
                        ? 'Your first $trialLimit free reel deal swipes are used up. Subscribe to unlock full deal details & swipe unlimited deals.'
                        : 'Your first $trialLimit reel deal swipes are free. Upgrade anytime for unlimited deal swipes across every shop.'),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 13,
                  height: 1.38,
                ),
              ),
              if (trialEnabled) ...[
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: status.freeUsageProgress,
                    minHeight: 7,
                    backgroundColor: Colors.white.withValues(alpha: 0.18),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      isLimitHit
                          ? const Color(0xFFF87171)
                          : const Color(0xFFFBBF24),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '$usedDisplay swipes used',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Free limit: $trialLimit',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // £2.00 / month Plan Summary Card (Single Clean Plan — Zero Payment Chooser Popups)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF0F2),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFEF0028), width: 1.8),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFEF0028), Color(0xFFFF2A4D)],
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.bolt_rounded,
                  color: Colors.white,
                  size: 26,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Unlimited Deal Swipes Pass',
                      style: TextStyle(
                        color: Color(0xFF0F172A),
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Automatically renews monthly. Cancel anytime.',
                      style: TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '£2.00',
                    style: TextStyle(
                      color: Color(0xFFEF0028),
                      fontSize: 23,
                      fontWeight: FontWeight.w900,
                      height: 1.0,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    '/ month',
                    style: TextStyle(
                      color: Color(0xFF99001A),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (MonetizationService.instance.isRewardsEnabled) ...[
          const SizedBox(height: 12),
          _buildCashbackAutoSubscribeCard(status, isActiveView: false),
        ],
        const SizedBox(height: 14),

        // Benefits List
        _buildPerkRow(
          Icons.all_inclusive_rounded,
          'Unlimited deal swipes on all reels & posts every month',
        ),
        const SizedBox(height: 9),
        _buildPerkRow(
          Icons.lock_open_rounded,
          'Unlock hidden deal details, prices & discounts instantly',
        ),
        const SizedBox(height: 9),
        _buildPerkRow(
          Icons.storefront_rounded,
          'Valid across every restaurant & shop on Reels with Deals',
        ),
        const SizedBox(height: 18),

        // ONE SINGLE One-Tap Subscribe CTA Button (Zero payment-method chooser)
        GestureDetector(
          onTap: isBusy ? null : _handleOneTapSubscribe,
          child: Container(
            height: 54,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFEF0028), Color(0xFFFF2A4D)],
              ),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFEF0028).withValues(alpha: 0.35),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: isBusy
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.5,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        _isVerifyingReturn
                            ? 'Confirming subscription...'
                            : ((MonetizationService.instance.cachedConfig
                                        ?.requiresAppUpdateForPayment ??
                                    true)
                                ? 'Checking availability...'
                                : 'Opening secure checkout...'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  )
                : const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.workspace_premium_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Subscribe · £2.00 / month',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          '£2.00 / month · Automatically renews monthly. Cancel anytime.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Color(0xFF64748B),
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton(
              onPressed:
                  (_isRestoring || isBusy) ? null : _handleRestorePurchases,
              child: _isRestoring
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF64748B),
                      ),
                    )
                  : const Text(
                      'Restore Purchases',
                      style: TextStyle(
                        color: Color(0xFF475569),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
            const Text('·', style: TextStyle(color: Color(0xFFCBD5E1))),
            TextButton(
              onPressed: isBusy ? null : () => Navigator.of(context).pop(false),
              child: const Text(
                'Maybe Later',
                style: TextStyle(
                  color: Color(0xFF64748B),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _handleRedeemCashbackMonth() async {
    if (_isRedeemingCashback) return;
    setState(() => _isRedeemingCashback = true);
    try {
      final cfg =
          await MonetizationService.instance.fetchConfig(forceRefresh: true);
      if (!mounted) return;
      if (cfg.requiresAppUpdateForPayment) {
        setState(() => _isRedeemingCashback = false);
        await _showUpdateAppForPaymentDialog(
          storeUrl: cfg.activeStoreUrl,
          hasNewerBuild: cfg.hasNewerAppBuild,
        );
        return;
      }
      final result =
          await RedCherrySubscriptionCashbackBridge.instance.redeemMonthNow();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor:
              result.ok ? const Color(0xFF059669) : const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
          content: Text(result.message),
        ),
      );
      if (result.ok) {
        HapticFeedback.mediumImpact();
      }
    } finally {
      if (mounted) setState(() => _isRedeemingCashback = false);
    }
  }

  Widget _buildCashbackAutoSubscribeCard(
    DealSubscriptionStatus status, {
    required bool isActiveView,
  }) {
    return ValueListenableBuilder<HnfHostSubscriptionSnapshot>(
      valueListenable:
          RedCherrySubscriptionCashbackBridge.instance.statusListenable,
      builder: (context, snap, _) {
        final int eligiblePence = snap.eligibleCashbackPence;
        final int pricePence = snap.monthlyPricePence;
        final double progress = snap.nextMonthProgress;
        final int remainingPence = snap.remainingPenceForNextMonth;
        final bool canRedeem = eligiblePence >= pricePence;

        final String headline = isActiveView
            ? 'Next Month Cashback Auto-Extend'
            : 'Auto-Subscribe with £2.00 Cashback';
        final String desc = isActiveView
            ? (canRedeem
                ? '£${(eligiblePence / 100).toStringAsFixed(2)} cashback ready — extend your pass for another month now!'
                : 'Collect £${(remainingPence / 100).toStringAsFixed(2)} more cashback in Shop & Save to automatically add another month (+30 days).')
            : (status.freeSwipesUsed >= status.freeLimit
                ? (canRedeem
                    ? '100 free swipes finished & £2.00 cashback ready — tap below to activate 1 month instantly!'
                    : '100 free swipes finished. Collect £${(remainingPence / 100).toStringAsFixed(2)} more cashback and 1 month will activate automatically — then every next £2.00 adds another month!')
                : 'After 100 free swipes finish, collecting £2.00 cashback automatically subscribes 1 month — and every £2.00 after automatically adds the next month.');

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF0FDF4),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: const Color(0xFF10B981).withValues(alpha: 0.45),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: const Color(0xFF059669),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.autorenew_rounded,
                      color: Colors.white,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          headline,
                          style: const TextStyle(
                            color: Color(0xFF064E3B),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '£${(eligiblePence / 100).toStringAsFixed(2)} / £${(pricePence / 100).toStringAsFixed(2)} cashback collected',
                          style: const TextStyle(
                            color: Color(0xFF047857),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  backgroundColor: const Color(0xFFD1FAE5),
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    Color(0xFF059669),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                desc,
                style: const TextStyle(
                  color: Color(0xFF065F46),
                  fontSize: 11.8,
                  height: 1.35,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (canRedeem) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: ElevatedButton.icon(
                    onPressed: (_isRedeemingCashback || snap.isProcessing)
                        ? null
                        : _handleRedeemCashbackMonth,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: (_isRedeemingCashback || snap.isProcessing)
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.bolt_rounded, size: 18),
                    label: Text(
                      isActiveView
                          ? 'Extend +1 Month Now (£2.00 Cashback)'
                          : 'Activate 1 Month Now (£2.00 Cashback)',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildPerkRow(IconData icon, String text) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: const Color(0xFFFFF0F2),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: const Color(0xFFEF0028), size: 16),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: Color(0xFF1E293B),
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
