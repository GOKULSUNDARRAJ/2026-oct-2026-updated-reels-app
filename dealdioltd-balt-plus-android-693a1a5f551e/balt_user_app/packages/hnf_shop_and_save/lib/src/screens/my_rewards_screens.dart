import 'package:flutter/material.dart';

import '../models/app_config.dart';
import '../state/hnf_rewards_controller.dart';
import '../theme/hnf_rewards_theme.dart';
import '../widgets/common_widgets.dart';
import 'wallet_package_screens.dart';

/// Screens 20–26 & 39–46: Universal wallet (5 separate buckets), subscription
/// savings, council tax, bank withdrawal, wallet top-up, and reward confirmation.
class HnfMyRewardsScreen extends StatelessWidget {
  const HnfMyRewardsScreen({
    super.key,
    required this.controller,
    required this.onBrowseBrands,
    required this.onOpenActivity,
    this.showBackButton = false,
  });

  final HnfRewardsController controller;
  final VoidCallback onBrowseBrands;
  final VoidCallback onOpenActivity;
  final bool showBackButton;

  @override
  Widget build(BuildContext context) {
    final appKey = controller.config?.appKey ?? controller.appKey;
    if (appKey != HnfAppKey.ddPoints) {
      return HnfBespokeWalletHubScreen(
        controller: controller,
        onBrowseBrands: onBrowseBrands,
        onOpenActivity: onOpenActivity,
        showBackButton: showBackButton,
      );
    }
    final c = HnfRewardsColors.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final config = controller.config!;
        final w = controller.wallet;
        return Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: showBackButton,
            title: const Text('My Wallet'),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              // Primary gradient cashback card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: c.heroGradient,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: c.primary.withValues(alpha: 0.25),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${config.appKey.displayName} · Available cashback',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      HnfMoney.format(w.availableCashbackPence),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 36,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.6,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _HeroMiniStat(
                          label: 'Pending',
                          value: HnfMoney.format(w.pendingCashbackPence),
                        ),
                        const SizedBox(width: 24),
                        _HeroMiniStat(
                          label: 'Reserved',
                          value: HnfMoney.format(w.reservedPence),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // Separated ledger buckets card (V3.3 §07)
              HnfSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Separated wallet balances',
                      style: TextStyle(
                        color: c.ink,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 6),
                    HnfKeyValueRow(
                      label: 'Available cashback',
                      value: HnfMoney.format(w.availableCashbackPence),
                      valueColor: c.cashbackGreen,
                    ),
                    HnfKeyValueRow(
                      label: 'Customer-funded principal',
                      value: HnfMoney.format(w.customerFundedPence),
                    ),
                    HnfKeyValueRow(
                      label: 'Restricted gift card value',
                      value: HnfMoney.format(w.restrictedGiftCardPence),
                      valueColor: c.inkMuted,
                    ),
                    if (w.reservedPence > 0)
                      HnfKeyValueRow(
                        label: 'Reserved (in-flight)',
                        value: HnfMoney.format(w.reservedPence),
                        valueColor: c.warningAmber,
                      ),
                    const SizedBox(height: 6),
                    Text(
                      'Balances are isolated to ${config.appKey.displayName}. No cross-app transfers by default; restricted gift cards cannot be cashed out.',
                      style: TextStyle(color: c.inkMuted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Use your rewards',
                style: TextStyle(
                  color: c.ink,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 10),
              for (final dest in config.enabledDestinations)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _buildDestinationTile(context, dest),
                ),
              if (config.features.enableWalletTopUp) ...[
                const SizedBox(height: 4),
                OutlinedButton.icon(
                  icon: const Icon(Icons.add_circle_outline_rounded),
                  label: const Text('Add money to wallet (demo)'),
                  onPressed: () {
                    final t = Theme.of(context);
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => Theme(
                          data: t,
                          child: HnfWalletTopUpScreen(controller: controller),
                        ),
                      ),
                    );
                  },
                ),
              ],
              const SizedBox(height: 10),
              OutlinedButton.icon(
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('View full wallet ledger & activity'),
                onPressed: onOpenActivity,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDestinationTile(
    BuildContext context,
    HnfRewardDestinationType type,
  ) {
    final c = HnfRewardsColors.of(context);
    final (icon, title, subtitle, VoidCallback onTap) = switch (type) {
      HnfRewardDestinationType.subscriptionSavings => (
          Icons.tv_rounded,
          'Subscription savings',
          'Apply cashback toward your next renewal',
          () => openHnfDestination(context, controller, type),
        ),
      HnfRewardDestinationType.councilTax => (
          Icons.account_balance_rounded,
          'Pay council tax',
          'One-off or scheduled payment with verified reference',
          () => openHnfDestination(context, controller, type),
        ),
      HnfRewardDestinationType.bankWithdrawal => (
          Icons.savings_outlined,
          'Withdraw cashback',
          'Transfer eligible cashback to verified bank account',
          () => openHnfDestination(context, controller, type),
        ),
      HnfRewardDestinationType.loyaltyConversion => (
          Icons.stars_rounded,
          'Convert to DD Points',
          'Optional funded loyalty conversion',
          () => openHnfDestination(context, controller, type),
        ),
      HnfRewardDestinationType.buyGiftCards => (
          Icons.card_giftcard_rounded,
          'Reuse for gift cards',
          'Apply cashback at checkout on 330+ UK brands',
          onBrowseBrands,
        ),
      HnfRewardDestinationType.charityDonation => (
          Icons.volunteer_activism_rounded,
          'Donate to charity',
          'Verified charity settlement (not automatically Gift Aid)',
          () => openHnfDestination(context, controller, type),
        ),
      HnfRewardDestinationType.mobileTopUp => (
          Icons.phone_android_rounded,
          'Mobile top-up',
          'Prepaid top-up (requires approved partner)',
          () => openHnfDestination(context, controller, type),
        ),
    };

    return HnfSurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: c.primaryTint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: c.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: c.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(color: c.inkMuted, fontSize: 12),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded),
        ],
      ),
    );
  }
}

void openHnfDestination(
  BuildContext context,
  HnfRewardsController controller,
  HnfRewardDestinationType type,
) {
  final Widget screen = switch (type) {
    HnfRewardDestinationType.subscriptionSavings =>
      HnfSubscriptionSavingsScreen(controller: controller),
    HnfRewardDestinationType.councilTax =>
      HnfCouncilTaxScreen(controller: controller),
    HnfRewardDestinationType.bankWithdrawal =>
      HnfBankWithdrawalScreen(controller: controller),
    HnfRewardDestinationType.loyaltyConversion => _GenericRewardApplyScreen(
        controller: controller,
        title: 'Convert to DD Points',
        actionLabel: 'Loyalty conversion',
        referenceHint: 'DD Points member ID',
        defaultReference: controller.session.externalCustomerId,
        notice:
            'Conversion rate and funding require confirmed DD Points agreement.',
      ),
    HnfRewardDestinationType.charityDonation => _GenericRewardApplyScreen(
        controller: controller,
        title: 'Charity donation',
        actionLabel: 'Charity donation',
        referenceHint: 'Registered charity name',
        defaultReference: 'Hillingdon Community Trust (Demo)',
        notice:
            'Charity contributions are not automatically Gift Aid eligible.',
      ),
    HnfRewardDestinationType.mobileTopUp => _GenericRewardApplyScreen(
        controller: controller,
        title: 'Mobile top-up',
        actionLabel: 'Mobile top-up',
        referenceHint: 'UK mobile number (demo)',
        defaultReference: '07700 900123',
        notice:
            'Mobile top-up remains disabled in production until approved provider agreement.',
      ),
    HnfRewardDestinationType.buyGiftCards =>
      HnfMyRewardsScreen(
        controller: controller,
        onBrowseBrands: () => Navigator.of(context).pop(),
        onOpenActivity: () => Navigator.of(context).pop(),
        showBackButton: true,
      ),
  };
  final inheritedTheme = Theme.of(context);
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => Theme(data: inheritedTheme, child: screen),
    ),
  );
}

/// Screens 21 & 22 — Saalai TV / Thirai subscription savings & renewal.
class HnfSubscriptionSavingsScreen extends StatelessWidget {
  const HnfSubscriptionSavingsScreen({super.key, required this.controller});

  final HnfRewardsController controller;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final annual = controller.session.subscriptionAnnualPence;
        final saved =
            controller.wallet.availableCashbackPence.clamp(0, annual);
        final remaining = annual - saved;
        final progress = annual == 0 ? 0.0 : saved / annual;
        final isFree = remaining == 0;

        return Scaffold(
          appBar: AppBar(title: const Text('Subscription savings')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              HnfSurfaceCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${controller.appKey.displayName} Annual Plan · ${HnfMoney.format(annual)}',
                      style: TextStyle(
                        color: c.inkMuted,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isFree
                          ? 'FREE renewal unlocked!'
                          : '${HnfMoney.format(remaining)} remaining to pay',
                      style: TextStyle(
                        color: isFree ? c.cashbackGreen : c.ink,
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 14),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 12,
                        backgroundColor: c.surfaceMuted,
                        valueColor: AlwaysStoppedAnimation(c.cashbackGreen),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${HnfMoney.format(saved)} saved of ${HnfMoney.format(annual)}',
                          style: TextStyle(
                            color: c.cashbackGreen,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          '${(progress * 100).round()}%',
                          style: TextStyle(
                            color: c.ink,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Declining remaining-cost trend',
                      style: TextStyle(
                        color: c.inkMuted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 86,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _DecliningCostPainter(
                          progress: progress,
                          lineColor: c.cashbackGreen,
                          gridColor: c.border,
                        ),
                      ),
                    ),
                    const Divider(height: 24),
                    HnfKeyValueRow(
                      label: 'Renewal date',
                      value: controller.session.subscriptionRenewalDate,
                    ),
                    HnfKeyValueRow(
                      label: 'Subscription ref',
                      value: controller.session.subscriptionReference ??
                          'SUB-DEMO-88412',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const HnfDemoNoticeBanner(
                text:
                    'Shopping does not guarantee a fully free subscription. Live renewal offset requires confirmed subscription billing integration.',
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: saved > 0
                    ? () {
                        final ok = controller.submitRewardUtilisation(
                          title: 'Subscription renewal credit',
                          reference: controller.session.subscriptionReference ??
                              'SUB-DEMO-88412',
                          amountPence: saved,
                        );
                        if (!ok) return;
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute<void>(
                            builder: (_) => _RewardDoneScreen(
                              title: isFree
                                  ? 'Free renewal requested!'
                                  : 'Renewal credit recorded',
                              subtitle:
                                  '${HnfMoney.format(saved)} applied toward renewal. External balance due: ${HnfMoney.format(remaining)} (demo only).',
                            ),
                          ),
                        );
                      }
                    : null,
                child: Text(
                  isFree
                      ? 'Confirm free renewal (demo)'
                      : 'Apply ${HnfMoney.format(saved)} to renewal (demo)',
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Screens 23, 43, 44 — Hillingdon council tax payment.
class HnfCouncilTaxScreen extends StatefulWidget {
  const HnfCouncilTaxScreen({super.key, required this.controller});

  final HnfRewardsController controller;

  @override
  State<HnfCouncilTaxScreen> createState() => _HnfCouncilTaxScreenState();
}

class _HnfCouncilTaxScreenState extends State<HnfCouncilTaxScreen> {
  final _refCtrl = TextEditingController(text: 'HIL-CT-4091823');
  final _amtCtrl = TextEditingController(text: '50.00');
  String _mode = 'One-off';

  @override
  void dispose() {
    _refCtrl.dispose();
    _amtCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    final avail = widget.controller.wallet.availableCashbackPence;
    return Scaffold(
      appBar: AppBar(title: const Text('Council tax payment')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          HnfSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HnfKeyValueRow(
                  label: 'Available eligible cashback',
                  value: HnfMoney.format(avail),
                  valueColor: c.cashbackGreen,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _refCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Council tax / business rates reference',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _amtCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Payment amount',
                    prefixText: '£ ',
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final m in const ['One-off', 'Scheduled threshold'])
                      ChoiceChip(
                        label: Text(m),
                        selected: _mode == m,
                        onSelected: (_) => setState(() => _mode = m),
                        selectedColor: c.primary,
                        labelStyle: TextStyle(
                          color: _mode == m ? Colors.white : c.ink,
                          fontWeight: FontWeight.w700,
                        ),
                        showCheckmark: false,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const HnfDemoNoticeBanner(
            text:
                'Council tax payments require a verified account reference and approved council payment rail agreement before production activation.',
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () {
              final pence = ((double.tryParse(_amtCtrl.text) ?? 0) * 100).round();
              if (pence <= 0 || pence > avail) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Enter an amount within available cashback'),
                  ),
                );
                return;
              }
              widget.controller.submitRewardUtilisation(
                title: 'Council tax ($_mode)',
                reference: _refCtrl.text.trim(),
                amountPence: pence,
              );
              Navigator.of(context).pushReplacement(
                MaterialPageRoute<void>(
                  builder: (_) => _RewardDoneScreen(
                    title: 'Demo request recorded',
                    subtitle:
                        '${HnfMoney.format(pence)} council tax request for ${_refCtrl.text.trim()} ($_mode). No real payment occurred.',
                  ),
                ),
              );
            },
            child: const Text('Submit council tax request (demo)'),
          ),
        ],
      ),
    );
  }
}

/// Screens 24, 40–42 — Verified bank withdrawal.
class HnfBankWithdrawalScreen extends StatefulWidget {
  const HnfBankWithdrawalScreen({super.key, required this.controller});

  final HnfRewardsController controller;

  @override
  State<HnfBankWithdrawalScreen> createState() =>
      _HnfBankWithdrawalScreenState();
}

class _HnfBankWithdrawalScreenState extends State<HnfBankWithdrawalScreen> {
  final _amtCtrl = TextEditingController(text: '25.00');

  @override
  void dispose() {
    _amtCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    final w = widget.controller.wallet;
    return Scaffold(
      appBar: AppBar(title: const Text('Withdraw cashback')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          HnfSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HnfKeyValueRow(
                  label: 'Eligible available cashback',
                  value: HnfMoney.format(w.availableCashbackPence),
                  valueColor: c.cashbackGreen,
                ),
                const Divider(height: 18),
                Row(
                  children: [
                    Icon(Icons.account_balance_rounded, color: c.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            w.verifiedBankName,
                            style: TextStyle(
                              color: c.ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Account ending ${w.verifiedBankMask}',
                            style: TextStyle(color: c.inkMuted, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    const HnfMintPill(label: 'Demo verified'),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _amtCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Withdrawal amount',
                    prefixText: '£ ',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const HnfDemoNoticeBanner(
            text:
                'Regulatory gate: cash withdrawal requires KYC identity verification, verified bank account, independent approval, and authorised payout partner.',
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () {
              final pence = ((double.tryParse(_amtCtrl.text) ?? 0) * 100).round();
              if (pence <= 0 || pence > w.availableCashbackPence) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Enter an amount within available cashback'),
                  ),
                );
                return;
              }
              widget.controller.submitRewardUtilisation(
                title: 'Bank withdrawal',
                reference: w.verifiedBankMask,
                amountPence: pence,
              );
              Navigator.of(context).pushReplacement(
                MaterialPageRoute<void>(
                  builder: (_) => _RewardDoneScreen(
                    title: 'Withdrawal requested (demo)',
                    subtitle:
                        '${HnfMoney.format(pence)} to ${w.verifiedBankMask}. Status: pending review & approval. No real payout sent.',
                  ),
                ),
              );
            },
            child: const Text('Request withdrawal (demo)'),
          ),
        ],
      ),
    );
  }
}

/// Screens 25 & 39 — Add money to wallet (customer-funded principal).
class HnfWalletTopUpScreen extends StatefulWidget {
  const HnfWalletTopUpScreen({super.key, required this.controller});

  final HnfRewardsController controller;

  @override
  State<HnfWalletTopUpScreen> createState() => _HnfWalletTopUpScreenState();
}

class _HnfWalletTopUpScreenState extends State<HnfWalletTopUpScreen> {
  int _amountPence = 5000;
  String _method = 'Pay by Bank';

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Add money to wallet')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          HnfSurfaceCard(
            child: HnfKeyValueRow(
              label: 'Current customer-funded balance',
              value: HnfMoney.format(widget.controller.wallet.customerFundedPence),
              bold: true,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Select top-up amount',
            style: TextStyle(color: c.ink, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final amt in const [5000, 10000, 20000, 30000])
                ChoiceChip(
                  label: Text(HnfMoney.formatWholeOrExact(amt)),
                  selected: _amountPence == amt,
                  onSelected: (_) => setState(() => _amountPence = amt),
                  selectedColor: c.primary,
                  labelStyle: TextStyle(
                    color: _amountPence == amt ? Colors.white : c.ink,
                    fontWeight: FontWeight.w700,
                  ),
                  showCheckmark: false,
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Funding method',
            style: TextStyle(color: c.ink, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final m in const ['Apple Pay', 'Card', 'Pay by Bank'])
                ChoiceChip(
                  label: Text(m),
                  selected: _method == m,
                  onSelected: (_) => setState(() => _method = m),
                  selectedColor: c.primary,
                  labelStyle: TextStyle(
                    color: _method == m ? Colors.white : c.ink,
                    fontWeight: FontWeight.w700,
                  ),
                  showCheckmark: false,
                ),
            ],
          ),
          const SizedBox(height: 16),
          const HnfDemoNoticeBanner(
            text:
                'Customer-funded balances stay strictly separate from HNF revenue and supplier float. Disabled in production until approved regulated/safeguarding partner is in place.',
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () {
              widget.controller.simulateWalletTopUp(
                _amountPence,
                methodLabel: _method,
              );
              Navigator.of(context).pushReplacement(
                MaterialPageRoute<void>(
                  builder: (_) => _RewardDoneScreen(
                    title: 'Wallet topped up (demo)',
                    subtitle:
                        'Added ${HnfMoney.format(_amountPence)} via $_method into your customer-funded balance.',
                  ),
                ),
              );
            },
            child: Text('Simulate top-up · ${HnfMoney.format(_amountPence)}'),
          ),
        ],
      ),
    );
  }
}

class _GenericRewardApplyScreen extends StatefulWidget {
  const _GenericRewardApplyScreen({
    required this.controller,
    required this.title,
    required this.actionLabel,
    required this.referenceHint,
    required this.defaultReference,
    required this.notice,
  });

  final HnfRewardsController controller;
  final String title;
  final String actionLabel;
  final String referenceHint;
  final String defaultReference;
  final String notice;

  @override
  State<_GenericRewardApplyScreen> createState() =>
      _GenericRewardApplyScreenState();
}

class _GenericRewardApplyScreenState extends State<_GenericRewardApplyScreen> {
  late final TextEditingController _refCtrl;
  final _amtCtrl = TextEditingController(text: '10.00');

  @override
  void initState() {
    super.initState();
    _refCtrl = TextEditingController(text: widget.defaultReference);
  }

  @override
  void dispose() {
    _refCtrl.dispose();
    _amtCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final avail = widget.controller.wallet.availableCashbackPence;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          HnfSurfaceCard(
            child: Column(
              children: [
                HnfKeyValueRow(
                  label: 'Available cashback',
                  value: HnfMoney.format(avail),
                  bold: true,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _refCtrl,
                  decoration: InputDecoration(labelText: widget.referenceHint),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _amtCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Amount',
                    prefixText: '£ ',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          HnfDemoNoticeBanner(text: widget.notice),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () {
              final pence = ((double.tryParse(_amtCtrl.text) ?? 0) * 100).round();
              if (pence <= 0 || pence > avail) return;
              widget.controller.submitRewardUtilisation(
                title: widget.actionLabel,
                reference: _refCtrl.text.trim(),
                amountPence: pence,
              );
              Navigator.of(context).pushReplacement(
                MaterialPageRoute<void>(
                  builder: (_) => _RewardDoneScreen(
                    title: 'Demo request recorded',
                    subtitle:
                        '${HnfMoney.format(pence)} ${widget.actionLabel.toLowerCase()} for ${_refCtrl.text.trim()}.',
                  ),
                ),
              );
            },
            child: Text('Confirm ${widget.actionLabel.toLowerCase()} (demo)'),
          ),
        ],
      ),
    );
  }
}

class _RewardDoneScreen extends StatelessWidget {
  const _RewardDoneScreen({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Confirmation')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Spacer(),
            Container(
              width: 78,
              height: 78,
              decoration: BoxDecoration(
                color: c.cashbackMint,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.check_rounded, size: 42, color: c.cashbackGreen),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: c.ink,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(color: c.inkMuted, fontSize: 13.5, height: 1.45),
            ),
            const Spacer(),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Back to My Wallet'),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroMiniStat extends StatelessWidget {
  const _HeroMiniStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.78),
            fontSize: 11.5,
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _DecliningCostPainter extends CustomPainter {
  const _DecliningCostPainter({
    required this.progress,
    required this.lineColor,
    required this.gridColor,
  });

  final double progress;
  final Color lineColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (final frac in const [0.15, 0.55, 0.92]) {
      canvas.drawLine(
        Offset(0, size.height * frac),
        Offset(size.width, size.height * frac),
        grid,
      );
    }
    final remaining = (1.0 - progress).clamp(0.0, 1.0);
    final pts = [
      1.0,
      1.0 - progress * 0.22,
      1.0 - progress * 0.48,
      1.0 - progress * 0.76,
      remaining,
    ];
    final path = Path();
    for (var i = 0; i < pts.length; i++) {
      final x = size.width * (i / (pts.length - 1));
      final y = size.height * (0.12 + (1 - pts[i]) * 0.78);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final lastX = size.width;
    final lastY = size.height * (0.12 + (1 - remaining) * 0.78);
    canvas.drawCircle(Offset(lastX - 4, lastY), 5, Paint()..color = lineColor);
  }

  @override
  bool shouldRepaint(covariant _DecliningCostPainter old) =>
      old.progress != progress || old.lineColor != lineColor;
}
