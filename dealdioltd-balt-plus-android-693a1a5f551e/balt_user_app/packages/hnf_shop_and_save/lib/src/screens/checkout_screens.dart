import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/brand_models.dart';
import '../models/checkout_models.dart';
import '../models/voucher_models.dart';
import '../state/hnf_rewards_controller.dart';
import '../theme/hnf_rewards_theme.dart';
import '../widgets/brand_logo_view.dart';
import '../widgets/common_widgets.dart';

/// Screen 10 — Choose voucher amount (fixed or exact custom GBP denomination).
class HnfChooseAmountScreen extends StatefulWidget {
  const HnfChooseAmountScreen({
    super.key,
    required this.controller,
    required this.brand,
    required this.onViewIssuedCard,
    required this.onContinueShopping,
  });

  final HnfRewardsController controller;
  final HnfBrand brand;
  final ValueChanged<HnfGiftCard> onViewIssuedCard;
  final VoidCallback onContinueShopping;

  @override
  State<HnfChooseAmountScreen> createState() => _HnfChooseAmountScreenState();
}

class _HnfChooseAmountScreenState extends State<HnfChooseAmountScreen> {
  late int _amountPence;
  late final TextEditingController _amountCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    final b = widget.brand;
    final opts = b.quickAmountOptionsPence;
    _amountPence = opts.contains(10000)
        ? 10000
        : (opts.contains(5000) ? 5000 : opts.first);
    _amountCtrl = TextEditingController(
      text: (_amountPence / 100).toStringAsFixed(
        _amountPence % 100 == 0 ? 0 : 2,
      ),
    );
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  void _selectPreset(int pence) {
    setState(() {
      _amountPence = pence;
      _error = null;
      _amountCtrl.text =
          (pence / 100).toStringAsFixed(pence % 100 == 0 ? 0 : 2);
    });
  }

  void _onCustomChanged(String raw) {
    final parsed = double.tryParse(raw.trim());
    if (parsed == null) {
      setState(() => _error = 'Enter a valid amount in GBP');
      return;
    }
    final pence = (parsed * 100).round();
    final b = widget.brand;
    String? err;
    if (pence < b.minPence || pence > b.maxPence) {
      err =
          'Amount must be between ${HnfMoney.formatWholeOrExact(b.minPence)} and ${HnfMoney.formatWholeOrExact(b.maxPence)}.';
    }
    setState(() {
      _amountPence = pence;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    final b = widget.brand;
    final estimatedCashback =
        (_amountPence.clamp(0, b.maxPence) * b.cashbackPct / 100.0).round();
    final canContinue = _error == null &&
        _amountPence >= b.minPence &&
        _amountPence <= b.maxPence;

    return Scaffold(
      appBar: AppBar(title: const Text('Choose voucher amount')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: canContinue
                ? () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => HnfSecureCheckoutScreen(
                          controller: widget.controller,
                          brand: b,
                          faceValuePence: _amountPence,
                          onViewIssuedCard: widget.onViewIssuedCard,
                          onContinueShopping: widget.onContinueShopping,
                        ),
                      ),
                    );
                  }
                : null,
            child: Text(
              'Continue · ${HnfMoney.format(_amountPence.clamp(0, b.maxPence))}',
            ),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          HnfSurfaceCard(
            child: Row(
              children: [
                if (b.isLocal)
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: (b.badgeAccent ?? c.primary).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.storefront_rounded,
                      color: b.badgeAccent ?? c.primary,
                    ),
                  )
                else
                  HnfBrandLogoView(
                    name: b.name,
                    logoKey: b.logoKey,
                    imageUrl: b.networkLogoUrl,
                    scale: 0.9,
                    maxWidth: 92,
                  ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        b.name,
                        style: TextStyle(
                          color: c.ink,
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        b.cashbackRateText,
                        style: TextStyle(
                          color: c.cashbackGreen,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            b.isFixedDenominationOnly
                ? 'Select fixed denomination'
                : 'Select amount',
            style: TextStyle(
              color: c.ink,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final opt in b.quickAmountOptionsPence)
                ChoiceChip(
                  label: Text(HnfMoney.formatWholeOrExact(opt)),
                  selected: _amountPence == opt,
                  onSelected: (_) => _selectPreset(opt),
                  selectedColor: c.primary,
                  labelStyle: TextStyle(
                    color: _amountPence == opt ? Colors.white : c.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  showCheckmark: false,
                ),
            ],
          ),
          if (!b.isFixedDenominationOnly) ...[
            const SizedBox(height: 18),
            Text(
              'Or enter exact custom amount',
              style: TextStyle(
                color: c.inkSecondary,
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _amountCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: _onCustomChanged,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              decoration: InputDecoration(
                prefixText: '£ ',
                prefixStyle: TextStyle(
                  color: c.ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
                errorText: _error,
                helperText:
                    'Range: ${HnfMoney.formatWholeOrExact(b.minPence)} – ${HnfMoney.formatWholeOrExact(b.maxPence)}',
              ),
            ),
          ],
          const SizedBox(height: 20),
          HnfSurfaceCard(
            backgroundColor: c.surfaceSubtle,
            child: Column(
              children: [
                HnfKeyValueRow(
                  label: 'Voucher face value',
                  value: HnfMoney.format(_amountPence.clamp(0, b.maxPence)),
                ),
                const Divider(height: 14),
                HnfKeyValueRow(
                  label: 'Estimated cashback (${b.shortCashbackPct})',
                  value: HnfMoney.format(estimatedCashback),
                  valueColor: c.cashbackGreen,
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Allocated to ${widget.controller.config!.rewardSummaryLabel} once confirmed.',
                    style: TextStyle(color: c.inkMuted, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Screen 11 — Secure checkout with wallet split & separate payment methods.
class HnfSecureCheckoutScreen extends StatefulWidget {
  const HnfSecureCheckoutScreen({
    super.key,
    required this.controller,
    required this.brand,
    required this.faceValuePence,
    required this.onViewIssuedCard,
    required this.onContinueShopping,
  });

  final HnfRewardsController controller;
  final HnfBrand brand;
  final int faceValuePence;
  final ValueChanged<HnfGiftCard> onViewIssuedCard;
  final VoidCallback onContinueShopping;

  @override
  State<HnfSecureCheckoutScreen> createState() =>
      _HnfSecureCheckoutScreenState();
}

class _HnfSecureCheckoutScreenState extends State<HnfSecureCheckoutScreen> {
  bool _useWallet = true;
  int _walletApplyPence = 0;
  late String _selectedMethodId;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final spendable = widget.controller.wallet.totalSpendablePence;
    final defaultUse = spendable >= 2000 ? 2000 : spendable;
    _walletApplyPence = defaultUse.clamp(0, widget.faceValuePence);
    _useWallet = _walletApplyPence > 0;
    final methods = widget.controller.paymentMethods;
    if (methods.isEmpty) {
      _selectedMethodId = 'card';
    } else if (defaultTargetPlatform == TargetPlatform.iOS &&
        methods.any((m) => m.id == 'apple_pay')) {
      _selectedMethodId = 'apple_pay';
    } else if (methods.any((m) => m.id == 'card')) {
      _selectedMethodId = 'card';
    } else {
      _selectedMethodId = methods.first.id;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    final ctrl = widget.controller;
    final wallet = ctrl.wallet;
    final maxWallet = wallet.totalSpendablePence < widget.faceValuePence
        ? wallet.totalSpendablePence
        : widget.faceValuePence;
    final quote = ctrl.buildQuote(
      brand: widget.brand,
      faceValuePence: widget.faceValuePence,
      requestedWalletPence: _useWallet ? _walletApplyPence : 0,
      paymentMethodId: _selectedMethodId,
    );
    final methods = ctrl.paymentMethods;
    final selectedMethod = methods.firstWhere(
      (m) => m.id == _selectedMethodId,
      orElse: () => methods.first,
    );
    final hasStripeGateway = ctrl.externalCheckoutGateway != null;

    return Scaffold(
      appBar: AppBar(title: const Text('Secure checkout')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: _submitting
                ? null
                : () async {
                    setState(() => _submitting = true);
                    final nav = Navigator.of(context);
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      final order = await ctrl.startOrderLiveOrDemo(
                        brand: widget.brand,
                        quote: quote,
                      );
                      HnfExternalCheckoutSession? stripeSession;
                      final gateway = ctrl.externalCheckoutGateway;
                      if (!quote.isWalletOnly &&
                          order.supplierState != HnfSupplierState.issued &&
                          gateway != null) {
                        stripeSession = await gateway.startExternalCheckout(
                          order: order,
                          quote: quote,
                          customerEmail: ctrl.session.maskedEmail,
                          customerName: ctrl.session.displayName,
                          externalCustomerId: ctrl.session.externalCustomerId,
                        );
                      }
                      if (!mounted) return;
                      nav.pushReplacement(
                        MaterialPageRoute<void>(
                          builder: (_) => HnfOrderProcessingScreen(
                            controller: ctrl,
                            initialOrder: order,
                            externalSession: stripeSession,
                            onViewIssuedCard: widget.onViewIssuedCard,
                            onContinueShopping: widget.onContinueShopping,
                          ),
                        ),
                      );
                    } catch (e) {
                      if (!mounted) return;
                      setState(() => _submitting = false);
                      final msg = e
                          .toString()
                          .replaceFirst('Bad state: ', '')
                          .trim();
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(msg.isNotEmpty
                              ? msg
                              : 'Unable to start Stripe checkout. Please try again.'),
                          backgroundColor: c.dangerRed,
                        ),
                      );
                    }
                  },
            child: _submitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    quote.isWalletOnly
                        ? 'Confirm wallet purchase · ${HnfMoney.format(quote.faceValuePence)}'
                        : hasStripeGateway
                            ? 'Pay ${HnfMoney.format(quote.externalShortfallPence)} with ${selectedMethod.label}'
                            : 'Pay ${HnfMoney.format(quote.externalShortfallPence)} with ${selectedMethod.label}',
                  ),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          HnfSurfaceCard(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${widget.brand.name} ${widget.brand.isLocal ? 'local voucher' : 'digital gift card'}',
                        style: TextStyle(
                          color: c.ink,
                          fontWeight: FontWeight.w700,
                          fontSize: 15.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Quote ${quote.quoteId} · Locked 5 min',
                        style: TextStyle(color: c.inkMuted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Text(
                  HnfMoney.format(quote.faceValuePence),
                  style: TextStyle(
                    color: c.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 19,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // Wallet split card
          HnfSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: _useWallet && maxWallet > 0,
                  activeThumbColor: c.primary,
                  onChanged: maxWallet > 0
                      ? (v) => setState(() {
                            _useWallet = v;
                            if (v && _walletApplyPence == 0) {
                              _walletApplyPence = maxWallet;
                            }
                          })
                      : null,
                  title: Text(
                    'Use eligible wallet balance',
                    style: TextStyle(
                      color: c.ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                  subtitle: Text(
                    '${HnfMoney.format(wallet.totalSpendablePence)} spendable '
                    '(${HnfMoney.format(wallet.customerFundedPence)} funded + ${HnfMoney.format(wallet.availableCashbackPence)} cashback)',
                    style: TextStyle(color: c.inkMuted, fontSize: 12),
                  ),
                ),
                if (_useWallet && maxWallet > 0) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Wallet contribution',
                          style: TextStyle(color: c.inkMuted, fontSize: 12.5),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        HnfMoney.format(quote.totalWalletUsedPence),
                        style: TextStyle(
                          color: c.primary,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: _walletApplyPence.toDouble().clamp(
                          0,
                          maxWallet.toDouble(),
                        ),
                    min: 0,
                    max: maxWallet.toDouble(),
                    divisions: (maxWallet ~/ 100).clamp(1, 200),
                    activeColor: c.primary,
                    onChanged: (v) =>
                        setState(() => _walletApplyPence = (v / 100).round() * 100),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () =>
                            setState(() => _walletApplyPence = maxWallet),
                        child: Text(
                          'Use max (${HnfMoney.format(maxWallet)})',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (!quote.isWalletOnly) ...[
            const SizedBox(height: 18),
            Text(
              'Payment method for ${HnfMoney.format(quote.externalShortfallPence)}',
              style: TextStyle(
                color: c.ink,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 8),
            for (final m in methods)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: HnfSurfaceCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  borderColor:
                      _selectedMethodId == m.id ? c.primary : c.border,
                  backgroundColor:
                      _selectedMethodId == m.id ? c.primaryTint : c.surface,
                  onTap: () => setState(() => _selectedMethodId = m.id),
                  child: Row(
                    children: [
                      Icon(
                        m.icon,
                        size: 24,
                        color: _selectedMethodId == m.id
                            ? c.primary
                            : c.inkSecondary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              m.label,
                              style: TextStyle(
                                color: c.ink,
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                            Text(
                              m.subtitle,
                              style: TextStyle(color: c.inkMuted, fontSize: 11.5),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        _selectedMethodId == m.id
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        color: _selectedMethodId == m.id
                            ? c.primary
                            : c.inkMuted,
                      ),
                    ],
                  ),
                ),
              ),
          ],
          const SizedBox(height: 12),
          HnfSurfaceCard(
            backgroundColor: c.surfaceSubtle,
            child: Column(
              children: [
                HnfKeyValueRow(
                  label: 'Gift card value',
                  value: HnfMoney.format(quote.faceValuePence),
                ),
                if (quote.totalWalletUsedPence > 0)
                  HnfKeyValueRow(
                    label: 'Wallet reservation',
                    value: '-${HnfMoney.format(quote.totalWalletUsedPence)}',
                    valueColor: c.primary,
                  ),
                const Divider(height: 14),
                HnfKeyValueRow(
                  label: 'External payment',
                  value: HnfMoney.format(quote.externalShortfallPence),
                  bold: true,
                ),
                HnfKeyValueRow(
                  label: 'Estimated cashback',
                  value: '+${HnfMoney.format(quote.estimatedCashbackPence)}',
                  valueColor: c.cashbackGreen,
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    hasStripeGateway
                        ? 'Destination: ${quote.cashbackDestinationLabel} · Secured by Stripe · No raw card data stored.'
                        : 'Destination: ${quote.cashbackDestinationLabel} · No raw card data stored in app.',
                    style: TextStyle(color: c.inkMuted, fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Screens 12 (Success), 13 (Processing), 14 (Failed), 15 (Issuance pending).
/// Demonstrates strict separation of Payment state vs Supplier issuance state.
class HnfOrderProcessingScreen extends StatefulWidget {
  const HnfOrderProcessingScreen({
    super.key,
    required this.controller,
    required this.initialOrder,
    required this.onViewIssuedCard,
    required this.onContinueShopping,
    this.externalSession,
  });

  final HnfRewardsController controller;
  final HnfOrder initialOrder;
  final ValueChanged<HnfGiftCard> onViewIssuedCard;
  final VoidCallback onContinueShopping;
  final HnfExternalCheckoutSession? externalSession;

  @override
  State<HnfOrderProcessingScreen> createState() =>
      _HnfOrderProcessingScreenState();
}

class _HnfOrderProcessingScreenState extends State<HnfOrderProcessingScreen>
    with WidgetsBindingObserver {
  bool _confirming = false;
  bool _stripeCancelled = false;
  String? _stripeStatusNotice;
  StreamSubscription<HnfExternalPaymentReturnEvent>? _returnSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final gateway = widget.controller.externalCheckoutGateway;
    final session = widget.externalSession;
    if (gateway != null && session != null) {
      _returnSub = gateway.returnStream.listen(_handleExternalReturn);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final pending = gateway.consumePendingReturnEvent();
        if (pending != null) {
          _handleExternalReturn(pending);
        }
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _returnSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        widget.externalSession != null &&
        !_confirming) {
      final order = widget.controller.activeOrder?.orderId ==
              widget.initialOrder.orderId
          ? widget.controller.activeOrder!
          : widget.initialOrder;
      if (order.supplierState != HnfSupplierState.issued) {
        unawaited(_verifyStripeAndIssue(silentIfUnpaid: true));
      }
    }
  }

  Future<void> _handleExternalReturn(
    HnfExternalPaymentReturnEvent event,
  ) async {
    if (!mounted) return;
    final session = widget.externalSession;
    if (session == null) return;
    if (event.sessionId.isNotEmpty && event.sessionId != session.sessionId) {
      return;
    }
    if (!event.isSuccess) {
      setState(() {
        _stripeCancelled = true;
        _stripeStatusNotice =
            'Stripe checkout was cancelled — no payment was taken.';
      });
      return;
    }
    setState(() {
      _stripeCancelled = false;
      _stripeStatusNotice = 'Stripe payment received — verifying & issuing card...';
    });
    await _verifyStripeAndIssue(silentIfUnpaid: false);
  }

  Future<void> _verifyStripeAndIssue({required bool silentIfUnpaid}) async {
    final gateway = widget.controller.externalCheckoutGateway;
    final session = widget.externalSession;
    if (gateway == null || session == null || _confirming) return;

    setState(() => _confirming = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final verification =
          await gateway.verifyExternalCheckout(session.sessionId);
      if (!mounted) return;
      if (verification.verified) {
        setState(() {
          _stripeCancelled = false;
          _stripeStatusNotice =
              'Stripe payment confirmed! Issuing your digital gift card...';
        });
        await widget.controller.confirmLiveSandboxOrDemo();
        if (!mounted) return;
        final err = widget.controller.lastOrderError;
        if (err != null && err.isNotEmpty) {
          messenger.showSnackBar(
            SnackBar(content: Text(err), backgroundColor: const Color(0xFFDC2626)),
          );
        }
      } else if (!silentIfUnpaid) {
        setState(() {
          _stripeStatusNotice = verification.errorMessage ??
              'Payment not completed yet (${verification.paymentStatus}). Tap below to finish in Stripe.';
        });
      }
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  Future<void> _reopenStripeCheckout() async {
    final gateway = widget.controller.externalCheckoutGateway;
    final session = widget.externalSession;
    if (gateway == null || session == null) return;
    setState(() {
      _stripeCancelled = false;
      _stripeStatusNotice = 'Opening Stripe Checkout...';
    });
    final ok = await gateway.reopenCheckoutUrl(session.checkoutUrl);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to reopen Stripe Checkout browser.'),
          backgroundColor: Color(0xFFDC2626),
        ),
      );
    }
  }

  Future<void> _handleConfirm(HnfRewardsColors c) async {
    if (_confirming) return;
    setState(() => _confirming = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.controller.confirmLiveSandboxOrDemo();
      if (!mounted) return;
      final err = widget.controller.lastOrderError;
      if (err != null && err.isNotEmpty) {
        messenger.showSnackBar(
          SnackBar(content: Text(err), backgroundColor: c.dangerRed),
        );
      }
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    final controller = widget.controller;
    final initialOrder = widget.initialOrder;
    final onViewIssuedCard = widget.onViewIssuedCard;
    final onContinueShopping = widget.onContinueShopping;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final order = controller.activeOrder?.orderId == initialOrder.orderId
            ? controller.activeOrder!
            : initialOrder;

        final isIssued = order.supplierState == HnfSupplierState.issued;
        final isFailed = order.paymentState == HnfPaymentState.failed ||
            order.paymentState == HnfPaymentState.refunded ||
            order.paymentState == HnfPaymentState.cancelled ||
            order.supplierState == HnfSupplierState.failed;
        final isPendingVoucher = !isFailed &&
            order.paymentState == HnfPaymentState.confirmed &&
            (order.supplierState == HnfSupplierState.pending ||
                order.supplierState == HnfSupplierState.unknown);

        return Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: isFailed,
            title: Text(
              isIssued
                  ? 'Purchase successful'
                  : isFailed
                      ? 'Payment unsuccessful'
                      : isPendingVoucher
                          ? 'Voucher on its way'
                          : 'Processing payment',
            ),
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const SizedBox(height: 16),
                Center(
                  child: Container(
                    width: 78,
                    height: 78,
                    decoration: BoxDecoration(
                      color: isIssued
                          ? c.cashbackMint
                          : isFailed
                              ? c.dangerBg
                              : isPendingVoucher
                                  ? c.warningBg
                                  : c.primaryTint,
                      shape: BoxShape.circle,
                    ),
                    child: isIssued
                        ? Icon(
                            Icons.check_rounded,
                            size: 42,
                            color: c.cashbackGreen,
                          )
                        : isFailed
                            ? Icon(
                                Icons.close_rounded,
                                size: 40,
                                color: c.dangerRed,
                              )
                            : isPendingVoucher
                                ? Icon(
                                    Icons.hourglass_top_rounded,
                                    size: 38,
                                    color: c.warningAmber,
                                  )
                                : Padding(
                                    padding: const EdgeInsets.all(22),
                                    child: CircularProgressIndicator(
                                      strokeWidth: 3,
                                      color: c.primary,
                                    ),
                                  ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  isIssued
                      ? 'Purchase successful!'
                      : isFailed
                          ? 'Payment could not be completed'
                          : isPendingVoucher
                              ? 'Your voucher is on its way'
                              : 'Confirming your payment',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: c.ink,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isIssued
                      ? 'Your voucher is ready and cashback has been posted to your wallet.'
                      : isFailed
                          ? 'Confirmed failed. No voucher was issued and any reserved wallet funds have been released.'
                          : isPendingVoucher
                              ? 'We will notify you as soon as the supplier confirms issuance. Do not purchase again.'
                              : 'Awaiting authoritative signed webhook confirmation. Do not make another payment while checked.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.inkMuted, fontSize: 13.5, height: 1.4),
                ),
                const SizedBox(height: 20),
                HnfSurfaceCard(
                  child: Column(
                    children: [
                      HnfKeyValueRow(label: 'Order ref', value: order.orderRef),
                      HnfKeyValueRow(label: 'Brand', value: order.brandName),
                      HnfKeyValueRow(
                        label: 'Gift card value',
                        value: HnfMoney.format(order.faceValuePence),
                      ),
                      if (order.totalWalletUsedPence > 0)
                        HnfKeyValueRow(
                          label: 'Wallet used',
                          value: HnfMoney.format(order.totalWalletUsedPence),
                        ),
                      HnfKeyValueRow(
                        label: 'External (${order.paymentMethodLabel})',
                        value: HnfMoney.format(order.externalPaidPence),
                      ),
                      HnfKeyValueRow(
                        label: 'Cashback',
                        value: isIssued
                            ? '+${HnfMoney.format(order.cashbackPence)} credited'
                            : isFailed
                                ? '£0.00'
                                : '${HnfMoney.format(order.cashbackPence)} pending',
                        valueColor: isIssued ? c.cashbackGreen : c.inkMuted,
                      ),
                      const Divider(height: 18),
                      HnfKeyValueRow(
                        label: 'Payment status',
                        value: order.paymentState.label,
                        valueColor: order.paymentState == HnfPaymentState.confirmed
                            ? c.cashbackGreen
                            : isFailed
                                ? c.dangerRed
                                : c.warningAmber,
                      ),
                      HnfKeyValueRow(
                        label: 'Supplier status',
                        value: order.supplierState.label,
                        valueColor: isIssued
                            ? c.cashbackGreen
                            : isPendingVoucher
                                ? c.warningAmber
                                : c.inkMuted,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                if (isIssued) ...[
                  FilledButton(
                    onPressed: () {
                      final card = order.issuedCardId != null
                          ? controller.findCardById(order.issuedCardId!)
                          : null;
                      if (card != null) {
                        onViewIssuedCard(card);
                      } else {
                        onContinueShopping();
                      }
                    },
                    child: const Text('View my gift card'),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: onContinueShopping,
                    child: const Text('Continue shopping'),
                  ),
                ] else if (isFailed) ...[
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Try another payment method'),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: onContinueShopping,
                    child: const Text('Back to Explore'),
                  ),
                ] else if (widget.externalSession != null && !isPendingVoucher) ...[
                  if (_stripeStatusNotice != null) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: _stripeCancelled ? c.dangerBg : c.primaryTint,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _stripeCancelled
                              ? c.dangerRed.withValues(alpha: 0.35)
                              : c.primaryBorderTint,
                        ),
                      ),
                      child: Text(
                        _stripeStatusNotice!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _stripeCancelled ? c.dangerRed : c.ink,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  FilledButton.icon(
                    onPressed: _confirming ? null : _reopenStripeCheckout,
                    icon: const Icon(Icons.lock_rounded, size: 18),
                    label: Text(
                      _stripeCancelled
                          ? 'Retry payment with Stripe · ${HnfMoney.format(widget.externalSession!.amountPence)}'
                          : 'Complete payment in Stripe · ${HnfMoney.format(widget.externalSession!.amountPence)}',
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: _confirming
                        ? null
                        : () => _verifyStripeAndIssue(silentIfUnpaid: false),
                    child: _confirming
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: c.primary,
                            ),
                          )
                        : const Text("I've paid — Verify with Stripe"),
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: _confirming
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: Text(
                      'Cancel & go back',
                      style: TextStyle(color: c.inkMuted),
                    ),
                  ),
                ] else ...[
                  const HnfDemoNoticeBanner(
                    text:
                        'Sandbox simulation controls — use these to test every canonical order/supplier state without live money movement.',
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _confirming ? null : () => _handleConfirm(c),
                    child: _confirming
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            controller.isLiveConnected
                                ? (isPendingVoucher
                                    ? 'Check voucher status (live API)'
                                    : 'Confirm payment (live sandbox API)')
                                : isPendingVoucher
                                    ? 'Simulate supplier voucher issued'
                                    : 'Simulate payment & issuance success',
                          ),
                  ),
                  if (!isPendingVoucher) ...[
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () =>
                          controller.simulatePaymentConfirmedVoucherPending(),
                      child: const Text('Simulate voucher issuance pending'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () => controller
                          .simulatePaymentConfirmedVoucherPending(
                        unknownStatus: true,
                      ),
                      child: const Text(
                        'Simulate supplier timeout (unknown → recover)',
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: controller.simulatePaymentFailed,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: c.dangerRed,
                        side: BorderSide(
                          color: c.dangerRed.withValues(alpha: 0.4),
                        ),
                      ),
                      child: const Text(
                        'Simulate payment failure (release wallet)',
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: onContinueShopping,
                      child: const Text('Back to Explore (notify when ready)'),
                    ),
                  ],
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
