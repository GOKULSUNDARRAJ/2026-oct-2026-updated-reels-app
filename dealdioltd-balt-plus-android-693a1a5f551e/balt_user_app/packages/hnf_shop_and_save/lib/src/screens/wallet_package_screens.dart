import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/app_config.dart';
import '../models/wallet_models.dart';
import '../state/hnf_rewards_controller.dart';
import '../theme/hnf_rewards_theme.dart';
import '../widgets/common_widgets.dart';
import 'my_rewards_screens.dart';

/// Unified two-tab My Rewards host for the 5 Wallet Handover Packages:
/// - UC01 Saalai TV / Thirai: `TV Subscription` | `Normal Wallet`
/// - UC02 Hillingdon Rewards: `Council Tax` | `General Wallet`
/// - UC03 Red Cherry: `Cash Wallet` (default) | `Council Savings`
/// - UC04 Charity Rewards: `My Wallet` (default) | `Charity Giving`
/// - UC05 Honey & Ghee: `Cash Wallet` (default) | `Honey & Ghee Wallet`
///
/// Universal invariant: switching tabs NEVER changes the customer's cashback
/// allocation preference; allocation is changed only via explicit consented action.
class HnfBespokeWalletHubScreen extends StatefulWidget {
  const HnfBespokeWalletHubScreen({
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
  State<HnfBespokeWalletHubScreen> createState() =>
      _HnfBespokeWalletHubScreenState();
}

class _HnfBespokeWalletHubScreenState extends State<HnfBespokeWalletHubScreen> {
  int _selectedTab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.controller.refreshWalletOverview();
    });
  }

  @override
  void didUpdateWidget(covariant HnfBespokeWalletHubScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller.appKey != widget.controller.appKey) {
      _selectedTab = 0;
      widget.controller.refreshWalletOverview();
    }
  }

  (String first, String second) _tabLabels(HnfAppKey key) {
    return switch (key) {
      HnfAppKey.saalaiTv || HnfAppKey.thirai => (
          'TV Subscription',
          'Normal Wallet',
        ),
      HnfAppKey.hillingdonRewards => ('Council Tax', 'General Wallet'),
      HnfAppKey.redCherry => ('Normal Wallet', 'Subscription'),
      HnfAppKey.charityRewards => ('My Wallet', 'Charity Giving'),
      HnfAppKey.honeyAndGhee => ('Cash Wallet', 'Honey & Ghee'),
      HnfAppKey.ddPoints => ('My Wallet', 'DD Points'),
    };
  }

  String _effectiveDestinationLabel(HnfAppKey key, HnfWalletOverview ov) {
    if (key == HnfAppKey.redCherry) {
      return ov.destination == HnfCashbackDestination.subscription
          ? 'Subscription'
          : 'Normal Wallet';
    }
    return ov.destinationLabel;
  }

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final cfg = widget.controller.config!;
        final labels = _tabLabels(cfg.appKey);
        final ov = widget.controller.walletOverview;

        return Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: widget.showBackButton,
            title: const Text('My Wallet'),
            actions: [
              IconButton(
                tooltip: 'Refresh wallet',
                icon: const Icon(Icons.refresh_rounded),
                onPressed: () => widget.controller.refreshFromBackend(),
              ),
            ],
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: _WalletTabBar(
                  firstLabel: labels.$1,
                  secondLabel: labels.$2,
                  selectedIndex: _selectedTab,
                  onChanged: (idx) => setState(() => _selectedTab = idx),
                ),
              ),
              // Explicit allocation destination indicator — NEVER mutated by tab switch!
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: c.surfaceMuted,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: c.border),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.alt_route_rounded,
                        size: 16,
                        color: c.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Future cashback → ${_effectiveDestinationLabel(cfg.appKey, ov)}',
                          style: TextStyle(
                            color: c.ink,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 34),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => _openPreferencesSheet(context, cfg),
                        child: const Text('Change'),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () => widget.controller.refreshFromBackend(),
                  child: _buildActiveTab(context, cfg),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildActiveTab(BuildContext context, HnfAppConfig cfg) {
    return switch (cfg.appKey) {
      HnfAppKey.saalaiTv || HnfAppKey.thirai => _selectedTab == 0
          ? _SaalaiSubscriptionTab(
              controller: widget.controller,
              onBrowseBrands: widget.onBrowseBrands,
              onOpenPreferences: () => _openPreferencesSheet(context, cfg),
            )
          : _CashWalletTab(
              controller: widget.controller,
              title: 'Normal Wallet',
              subtitle:
                  'Spendable GBP cash balance for gift cards or eligible bank withdrawal.',
              onBrowseBrands: widget.onBrowseBrands,
              onOpenActivity: widget.onOpenActivity,
            ),
      HnfAppKey.hillingdonRewards => _selectedTab == 0
          ? _CouncilSavingsTab(
              controller: widget.controller,
              defaultCouncilName: 'London Borough of Hillingdon',
              onOpenPreferences: () => _openPreferencesSheet(context, cfg),
            )
          : _CashWalletTab(
              controller: widget.controller,
              title: 'General Wallet',
              subtitle:
                  'Spendable cash for national & local vouchers or eligible cashback withdrawal.',
              onBrowseBrands: widget.onBrowseBrands,
              onOpenActivity: widget.onOpenActivity,
            ),
      HnfAppKey.redCherry => _selectedTab == 0
          ? _CashWalletTab(
              controller: widget.controller,
              title: 'Normal Wallet',
              subtitle:
                  'Real GBP monetary cash only — spend on gift cards, withdraw, or auto-fund your £2/month Subscription.',
              onBrowseBrands: widget.onBrowseBrands,
              onOpenActivity: widget.onOpenActivity,
            )
          : _RedCherrySubscriptionTab(
              controller: widget.controller,
              onBrowseBrands: widget.onBrowseBrands,
              onOpenPreferences: () => _openPreferencesSheet(context, cfg),
            ),
      HnfAppKey.charityRewards => _selectedTab == 0
          ? _CashWalletTab(
              controller: widget.controller,
              title: 'My Wallet',
              subtitle:
                  'Personal spendable cash. Personal top-ups stay in My Wallet and are never donated.',
              onBrowseBrands: widget.onBrowseBrands,
              onOpenActivity: widget.onOpenActivity,
            )
          : _CharityGivingTab(
              controller: widget.controller,
              onOpenPreferences: () => _openPreferencesSheet(context, cfg),
            ),
      HnfAppKey.honeyAndGhee => _selectedTab == 0
          ? _CashWalletTab(
              controller: widget.controller,
              title: 'Cash Wallet',
              subtitle:
                  'General spendable balance. Personal added cash is kept separate from Honey & Ghee shop rewards.',
              onBrowseBrands: widget.onBrowseBrands,
              onOpenActivity: widget.onOpenActivity,
            )
          : _HoneyGheeRetailerTab(
              controller: widget.controller,
              onOpenPreferences: () => _openPreferencesSheet(context, cfg),
            ),
      HnfAppKey.ddPoints => _CashWalletTab(
          controller: widget.controller,
          title: 'Cashback Wallet',
          subtitle: 'Available GBP cashback ready for gift cards or DD Points.',
          onBrowseBrands: widget.onBrowseBrands,
          onOpenActivity: widget.onOpenActivity,
        ),
    };
  }

  Future<void> _openPreferencesSheet(
    BuildContext context,
    HnfAppConfig cfg,
  ) async {
    final inheritedTheme = Theme.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => Theme(
        data: inheritedTheme,
        child: _CashbackPreferencesSheet(
          controller: widget.controller,
          appKey: cfg.appKey,
        ),
      ),
    );
  }
}

class _WalletTabBar extends StatelessWidget {
  const _WalletTabBar({
    required this.firstLabel,
    required this.secondLabel,
    required this.selectedIndex,
    required this.onChanged,
  });

  final String firstLabel;
  final String secondLabel;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          _TabPill(
            label: firstLabel,
            selected: selectedIndex == 0,
            onTap: () => onChanged(0),
          ),
          _TabPill(
            label: secondLabel,
            selected: selectedIndex == 1,
            onTap: () => onChanged(1),
          ),
        ],
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          constraints: const BoxConstraints(minHeight: 42),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? c.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected ? Colors.white : c.ink,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// SHARED CASH / NORMAL / GENERAL WALLET TAB
// =============================================================================
class _CashWalletTab extends StatelessWidget {
  const _CashWalletTab({
    required this.controller,
    required this.title,
    required this.subtitle,
    required this.onBrowseBrands,
    required this.onOpenActivity,
    this.showMoveToCouncil = false,
  });

  final HnfRewardsController controller;
  final String title;
  final String subtitle;
  final VoidCallback onBrowseBrands;
  final VoidCallback onOpenActivity;
  final bool showMoveToCouncil;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    final w = controller.wallet;
    final cfg = controller.config!;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: c.heroGradient,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: c.primary.withValues(alpha: 0.22),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${cfg.appKey.displayName} · $title',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                HnfMoney.format(w.totalSpendablePence),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 34,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Available to spend (${HnfMoney.format(w.availableCashbackPence)} earned cashback + ${HnfMoney.format(w.customerFundedPence)} added money)',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.88),
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 20,
                runSpacing: 6,
                children: [
                  _WhiteStat(
                    label: 'Pending cashback',
                    value: HnfMoney.format(w.pendingCashbackPence),
                  ),
                  _WhiteStat(
                    label: 'Reserved',
                    value: HnfMoney.format(w.reservedPence),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        HnfSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Separated ledger balances',
                style: TextStyle(
                  color: c.ink,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(color: c.inkMuted, fontSize: 12),
              ),
              const SizedBox(height: 10),
              HnfKeyValueRow(
                label: 'Earned cashback (withdrawable)',
                value: HnfMoney.format(w.availableCashbackPence),
                valueColor: c.cashbackGreen,
              ),
              HnfKeyValueRow(
                label: 'Added money (customer-funded)',
                value: HnfMoney.format(w.customerFundedPence),
              ),
              HnfKeyValueRow(
                label: 'Pending cashback (unconfirmed)',
                value: HnfMoney.format(w.pendingCashbackPence),
                valueColor: c.inkMuted,
              ),
              HnfKeyValueRow(
                label: 'Restricted gift cards',
                value: HnfMoney.format(w.restrictedGiftCardPence),
                valueColor: c.inkMuted,
              ),
              if (w.reservedPence > 0)
                HnfKeyValueRow(
                  label: 'Reserved (in-flight)',
                  value: HnfMoney.format(w.reservedPence),
                  valueColor: c.warningAmber,
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            icon: const Icon(Icons.card_giftcard_rounded),
            label: const Text('Spend on Gift Cards'),
            onPressed: onBrowseBrands,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                ),
                icon: const Icon(Icons.savings_outlined, size: 18),
                label: const Text('Withdraw'),
                onPressed: () => openHnfDestination(
                  context,
                  controller,
                  HnfRewardDestinationType.bankWithdrawal,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                ),
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: const Text('Activity'),
                onPressed: onOpenActivity,
              ),
            ),
          ],
        ),
        if (showMoveToCouncil) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            icon: const Icon(Icons.swap_horiz_rounded, size: 18),
            label: const Text('Move cashback to Council Savings'),
            onPressed: () => _showTransferSheet(
              context,
              controller: controller,
              title: 'Move cashback to Council Savings',
              fromBucket: 'available_cashback',
              toBucket: 'council_tax_savings',
              maxPence: w.availableCashbackPence,
              helper:
                  'Moves confirmed earned cashback into your Red Cherry Council Savings pot.',
            ),
          ),
        ],
      ],
    );
  }
}

// =============================================================================
// UC01 — SAALAI TV & THIRAI SMART CASHBACK WALLET TAB
// =============================================================================
class _SaalaiSubscriptionTab extends StatelessWidget {
  const _SaalaiSubscriptionTab({
    required this.controller,
    required this.onBrowseBrands,
    required this.onOpenPreferences,
  });

  final HnfRewardsController controller;
  final VoidCallback onBrowseBrands;
  final VoidCallback onOpenPreferences;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    final sub = controller.walletOverview.subscription;
    final appName = controller.config!.appKey.displayName;

    if (!sub.linked) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: c.heroGradient,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.tv_rounded, color: Colors.white, size: 32),
                const SizedBox(height: 10),
                Text(
                  'Make your next $appName renewal FREE',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Link your TV subscription via mobile OTP. Save £100 for 12 months renewal, then earn extra whole months at £10 each.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: c.primary,
                    ),
                    onPressed: () => _openLinkWizard(context),
                    child: const Text('Link TV subscription'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          HnfSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'How it works',
                  style: TextStyle(
                    color: c.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                  ),
                ),
                const SizedBox(height: 8),
                HnfKeyValueRow(
                  label: '12-month renewal target',
                  value: HnfMoney.format(sub.annualPricePence),
                  bold: true,
                ),
                HnfKeyValueRow(
                  label: 'Each extra whole month',
                  value: HnfMoney.format(sub.extraMonthPricePence),
                ),
                HnfKeyValueRow(
                  label: 'Release to Normal Wallet',
                  value: 'Anytime (explicit transfer)',
                ),
              ],
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        // Hero remaining-cost card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: c.heroGradient,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                sub.annualRenewedThisCycle
                    ? 'Annual renewal applied · Extra months mode'
                    : 'Remaining to pay for 12-month renewal',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                HnfMoney.format(sub.remainingAnnualCostPence),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 36,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: sub.progressRatio,
                  minHeight: 10,
                  backgroundColor: Colors.white.withValues(alpha: 0.25),
                  valueColor: const AlwaysStoppedAnimation(Color(0xFF34D399)),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 18,
                runSpacing: 6,
                children: [
                  _WhiteStat(
                    label: 'Subscription savings',
                    value: HnfMoney.format(sub.savingsPence),
                  ),
                  _WhiteStat(
                    label: 'Projected extra',
                    value: '+${sub.projectedExtraMonths} mo',
                  ),
                  _WhiteStat(
                    label: 'Confirmed extra',
                    value: '+${sub.confirmedExtraMonths} mo',
                  ),
                ],
              ),
              if (sub.pendingCashbackPence > 0) ...[
                const SizedBox(height: 8),
                Text(
                  'Pending cashback (excluded until confirmed): ${HnfMoney.format(sub.pendingCashbackPence)}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.84),
                    fontSize: 11.5,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Real dated ledger declining-cost graph
        HnfSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Remaining cost trend',
                    style: TextStyle(
                      color: c.ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  Text(
                    'Ledger-backed',
                    style: TextStyle(
                      color: c.cashbackGreen,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 92,
                width: double.infinity,
                child: CustomPaint(
                  painter: _LedgerDecliningGraphPainter(
                    points: sub.graph,
                    maxTargetPence: sub.annualPricePence,
                    lineColor: c.cashbackGreen,
                    gridColor: c.border,
                  ),
                ),
              ),
              const Divider(height: 22),
              HnfKeyValueRow(
                label: 'Subscriber ID',
                value: sub.subscriberId ?? 'Linked',
              ),
              HnfKeyValueRow(
                label: 'TV Box ID',
                value: sub.boxId ?? '—',
              ),
              HnfKeyValueRow(
                label: 'Current expiry date',
                value: sub.currentExpiryDate ?? '—',
                bold: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (sub.canApplyAnnualRenewal)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SizedBox(
              height: 52,
              child: FilledButton.icon(
                icon: const Icon(Icons.verified_rounded),
                label: Text(
                  'Apply 12-month renewal (${HnfMoney.format(sub.annualPricePence)})',
                ),
                onPressed: () => _confirmRenew(context),
              ),
            ),
          ),
        if (sub.canApplyExtraMonths)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SizedBox(
              height: 52,
              child: FilledButton.icon(
                icon: const Icon(Icons.add_circle_outline_rounded),
                label: Text(
                  'Apply extra whole months (up to ${sub.projectedExtraMonths} mo)',
                ),
                onPressed: () => _openExtendDialog(context, sub),
              ),
            ),
          ),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: onOpenPreferences,
                child: const Text('Preferences'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: sub.savingsPence > 0
                    ? () => _showTransferSheet(
                          context,
                          controller: controller,
                          title: 'Release savings to Normal Wallet',
                          fromBucket: 'subscription_savings',
                          toBucket: 'available_cashback',
                          maxPence: sub.savingsPence,
                          helper:
                              'Releases confirmed subscription savings into your Normal Wallet. Remaining renewal cost will increase by the released amount.',
                        )
                    : null,
                child: const Text('Release savings'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
          icon: const Icon(Icons.shopping_bag_outlined, size: 18),
          label: const Text('Shop gift cards to grow savings'),
          onPressed: onBrowseBrands,
        ),
        if (sub.events.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Subscription history',
            style: TextStyle(
              color: c.ink,
              fontWeight: FontWeight.w700,
              fontSize: 14.5,
            ),
          ),
          const SizedBox(height: 8),
          for (final ev in sub.events.take(8))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: HnfSurfaceCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(Icons.history_rounded, size: 18, color: c.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ev.reference.isNotEmpty
                                ? ev.reference
                                : ev.eventType.replaceAll('_', ' '),
                            style: TextStyle(
                              color: c.ink,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            ev.newExpiryDate != null
                                ? 'New expiry: ${ev.newExpiryDate}'
                                : ev.createdAt.split('T').first,
                            style: TextStyle(color: c.inkMuted, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    if (ev.amountPence > 0)
                      Text(
                        HnfMoney.format(ev.amountPence),
                        style: TextStyle(
                          color: c.ink,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }

  Future<void> _openLinkWizard(BuildContext context) async {
    final inheritedTheme = Theme.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => Theme(
        data: inheritedTheme,
        child: _LinkSubscriptionSheet(controller: controller),
      ),
    );
  }

  Future<void> _confirmRenew(BuildContext context) async {
    final res = await controller.applySubscriptionRenewal();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          res.ok
              ? '12-month TV subscription renewal confirmed!'
              : (res.error ?? 'Renewal failed'),
        ),
      ),
    );
  }

  Future<void> _openExtendDialog(
    BuildContext context,
    HnfSubscriptionOverview sub,
  ) async {
    int months = 1;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Apply extra whole months'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Each extra month costs ${HnfMoney.format(sub.extraMonthPricePence)}. Available: ${sub.projectedExtraMonths} month(s).',
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    onPressed:
                        months > 1 ? () => setState(() => months--) : null,
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Text(
                      '$months month${months > 1 ? 's' : ''}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: months < sub.projectedExtraMonths
                        ? () => setState(() => months++)
                        : null,
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                final res = await controller.applySubscriptionExtraMonths(months);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      res.ok
                          ? 'Applied +$months extra month(s)!'
                          : (res.error ?? 'Could not extend subscription'),
                    ),
                  ),
                );
              },
              child: Text(
                'Apply (${HnfMoney.format(months * sub.extraMonthPricePence)})',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LinkSubscriptionSheet extends StatefulWidget {
  const _LinkSubscriptionSheet({required this.controller});
  final HnfRewardsController controller;

  @override
  State<_LinkSubscriptionSheet> createState() => _LinkSubscriptionSheetState();
}

class _LinkSubscriptionSheetState extends State<_LinkSubscriptionSheet> {
  final _phoneCtrl = TextEditingController(text: '+447700900123');
  final _otpCtrl = TextEditingController();
  int _step = 0;
  String? _challengeId;
  String? _sandboxHint;
  Map<String, dynamic>? _preview;
  bool _optIn = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Link TV Subscription',
              style: TextStyle(
                color: c.ink,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _step == 0
                  ? 'Step 1 of 3 · Enter the mobile number registered on your TV subscription.'
                  : _step == 1
                      ? 'Step 2 of 3 · Verify the 6-digit OTP code.'
                      : 'Step 3 of 3 · Confirm your subscription details and cashback destination.',
              style: TextStyle(color: c.inkMuted, fontSize: 12.5),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: TextStyle(color: c.dangerRed, fontSize: 12.5)),
            ],
            const SizedBox(height: 14),
            if (_step == 0) ...[
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Registered UK mobile number',
                  hintText: '+447700900123',
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: _busy ? null : _lookup,
                  child: Text(_busy ? 'Sending code…' : 'Send verification code'),
                ),
              ),
            ] else if (_step == 1) ...[
              if (_sandboxHint != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: HnfDemoNoticeBanner(
                    text: 'Sandbox verification code: $_sandboxHint',
                  ),
                ),
              TextField(
                controller: _otpCtrl,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(
                  labelText: '6-digit verification code',
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: _busy ? null : _verify,
                  child: Text(_busy ? 'Verifying…' : 'Verify code'),
                ),
              ),
            ] else ...[
              HnfSurfaceCard(
                child: Column(
                  children: [
                    HnfKeyValueRow(
                      label: 'Subscriber ID',
                      value: (_preview?['subscriber_id'] ?? 'STV-0001').toString(),
                    ),
                    HnfKeyValueRow(
                      label: 'Box ID',
                      value: (_preview?['box_id'] ?? 'BOX-UK').toString(),
                    ),
                    HnfKeyValueRow(
                      label: 'Plan',
                      value: (_preview?['plan_name'] ?? 'Annual Plan').toString(),
                    ),
                    HnfKeyValueRow(
                      label: 'Annual target',
                      value: HnfMoney.format(
                        (_preview?['annual_price_pence'] as num?)?.toInt() ?? 10000,
                      ),
                    ),
                    HnfKeyValueRow(
                      label: 'Expiry date',
                      value: (_preview?['current_expiry_date'] ?? '—').toString(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _optIn,
                onChanged: (v) => setState(() => _optIn = v ?? false),
                title: const Text(
                  'Route future cashback to TV Subscription Savings',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  'Existing Normal Wallet balances remain untouched; you can switch back anytime.',
                  style: TextStyle(fontSize: 11.5),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: _busy ? null : _confirmLink,
                  child: Text(_busy ? 'Linking…' : 'Confirm & link subscription'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _lookup() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final res = await widget.controller.lookupSubscription(_phoneCtrl.text.trim());
    if (!mounted) return;
    if (!res.ok) {
      setState(() {
        _busy = false;
        _error = res.error ?? 'Lookup failed';
      });
      return;
    }
    final hint = res.data?['sandbox_otp_hint'] as String?;
    setState(() {
      _busy = false;
      _challengeId = res.data?['challenge_id'] as String?;
      _sandboxHint = hint;
      if (hint != null) _otpCtrl.text = hint;
      _step = 1;
    });
  }

  Future<void> _verify() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final res = await widget.controller.verifySubscriptionOtp(
      _challengeId ?? '',
      _otpCtrl.text.trim(),
    );
    if (!mounted) return;
    if (!res.ok) {
      setState(() {
        _busy = false;
        _error = res.error ?? 'Invalid code';
      });
      return;
    }
    setState(() {
      _busy = false;
      _preview = res.data?['preview'] as Map<String, dynamic>?;
      _step = 2;
    });
  }

  Future<void> _confirmLink() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final res = await widget.controller.linkSubscription(
      challengeId: _challengeId ?? '',
      otpCode: _otpCtrl.text.trim(),
      optInCashback: _optIn,
    );
    if (!mounted) return;
    if (!res.ok) {
      setState(() {
        _busy = false;
        _error = res.error ?? 'Linking failed';
      });
      return;
    }
    Navigator.of(context).pop();
  }
}

// =============================================================================
// UC02 (HILLINGDON) & UC03 (RED CHERRY OPTIONAL) — COUNCIL TAX SAVINGS TAB
// =============================================================================
class _CouncilSavingsTab extends StatelessWidget {
  const _CouncilSavingsTab({
    required this.controller,
    required this.defaultCouncilName,
    required this.onOpenPreferences,
  });

  final HnfRewardsController controller;
  final String defaultCouncilName;
  final VoidCallback onOpenPreferences;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    final cnc = controller.walletOverview.council;

    if (!cnc.configured) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: c.heroGradient,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.account_balance_rounded,
                  color: Colors.white,
                  size: 32,
                ),
                const SizedBox(height: 10),
                const Text(
                  'Set up your monthly Council Tax savings goal',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Start in Manual mode (self-entered monthly target). Track your real funding gap from verified cashback and move savings anytime.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: c.primary,
                    ),
                    onPressed: () => _openCouncilSetup(context, cnc),
                    child: const Text('Set up Council Savings'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const HnfDemoNoticeBanner(
            text:
                'Direct Linked Council API mode is feature-gated until local authority API approval. Manual mode is active today.',
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: c.heroGradient,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      cnc.councilName,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      cnc.targetSourceLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Monthly funding gap',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.8),
                  fontSize: 12,
                ),
              ),
              Text(
                HnfMoney.format(cnc.fundingGapPence),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 36,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                ),
              ),
              if (cnc.fundingGapPence == 0 && !cnc.billPaidVerified)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Target covered by savings — your council bill is not automatically paid.',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.92),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: cnc.progressRatio,
                  minHeight: 10,
                  backgroundColor: Colors.white.withValues(alpha: 0.25),
                  valueColor: const AlwaysStoppedAnimation(Color(0xFF34D399)),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 18,
                runSpacing: 6,
                children: [
                  _WhiteStat(
                    label: 'Council savings',
                    value: HnfMoney.format(cnc.savingsPence),
                  ),
                  _WhiteStat(
                    label: 'Monthly target',
                    value: HnfMoney.format(cnc.monthlyTargetPence),
                  ),
                  _WhiteStat(
                    label: 'Pending',
                    value: HnfMoney.format(cnc.pendingCashbackPence),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        HnfSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Monthly funding gap trend',
                    style: TextStyle(
                      color: c.ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  TextButton(
                    onPressed: () => _openCouncilSetup(context, cnc),
                    child: const Text('Edit target'),
                  ),
                ],
              ),
              SizedBox(
                height: 86,
                width: double.infinity,
                child: CustomPaint(
                  painter: _LedgerDecliningGraphPainter(
                    points: cnc.graph,
                    maxTargetPence: cnc.monthlyTargetPence,
                    lineColor: c.cashbackGreen,
                    gridColor: c.border,
                  ),
                ),
              ),
              const Divider(height: 20),
              HnfKeyValueRow(
                label: 'Account reference',
                value: cnc.accountReference ?? 'Manual tracker',
              ),
              HnfKeyValueRow(
                label: 'Due day of month',
                value: 'Day ${cnc.dueDayOfMonth}',
              ),
              if (cnc.selfReportedForCyclePence > 0)
                HnfKeyValueRow(
                  label: 'Self-reported manual payments',
                  value: HnfMoney.format(cnc.selfReportedForCyclePence),
                  valueColor: c.inkMuted,
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                label: const Text('Move savings'),
                onPressed: () => _openCouncilMoveSheet(context),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50)),
                icon: const Icon(Icons.note_add_outlined, size: 18),
                label: const Text('Record manual'),
                onPressed: () => _openManualRecordSheet(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
          onPressed: onOpenPreferences,
          child: const Text('Cashback destination preferences'),
        ),
        if (cnc.records.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Recorded manual & council entries',
            style: TextStyle(
              color: c.ink,
              fontWeight: FontWeight.w700,
              fontSize: 14.5,
            ),
          ),
          const SizedBox(height: 8),
          for (final rec in cnc.records.take(8))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: HnfSurfaceCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(
                      rec.isManualSelfReport
                          ? Icons.edit_note_rounded
                          : Icons.account_balance_rounded,
                      size: 18,
                      color: c.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            rec.isManualSelfReport
                                ? 'Self-reported payment (no wallet debit)'
                                : 'Council payment (${rec.status})',
                            style: TextStyle(
                              color: c.ink,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            '${rec.paymentDate}${rec.reference != null ? ' · Ref ${rec.reference}' : ''}',
                            style: TextStyle(color: c.inkMuted, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      HnfMoney.format(rec.amountPence),
                      style: TextStyle(
                        color: c.ink,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }

  Future<void> _openCouncilSetup(
    BuildContext context,
    HnfCouncilOverview current,
  ) async {
    final nameCtrl = TextEditingController(
      text: current.configured ? current.councilName : defaultCouncilName,
    );
    final refCtrl = TextEditingController(text: current.accountReference ?? '');
    final targetCtrl = TextEditingController(
      text: current.monthlyTargetPence > 0
          ? (current.monthlyTargetPence / 100).toStringAsFixed(2)
          : '205.00',
    );
    bool optIn = controller.walletOverview.destination ==
            HnfCashbackDestination.council ||
        !current.configured;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Council Tax target (Manual mode)',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Council name'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: targetCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Monthly target (GBP)',
                    prefixText: '£ ',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: refCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Council account reference (optional)',
                  ),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: optIn,
                  onChanged: (v) => setState(() => optIn = v ?? false),
                  title: const Text(
                    'Route future cashback into Council Tax Savings',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    onPressed: () async {
                      final pence =
                          ((double.tryParse(targetCtrl.text) ?? 0) * 100)
                              .round();
                      if (pence < 100) return;
                      Navigator.of(ctx).pop();
                      final res = await controller.setupCouncilAccount(
                        councilName: nameCtrl.text.trim().isEmpty
                            ? defaultCouncilName
                            : nameCtrl.text.trim(),
                        accountReference: refCtrl.text.trim(),
                        monthlyTargetPence: pence,
                        dueDayOfMonth: 1,
                        optInCashback: optIn,
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            res.ok
                                ? 'Council Tax savings goal saved.'
                                : (res.error ?? 'Failed to save target'),
                          ),
                        ),
                      );
                    },
                    child: const Text('Save monthly goal'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openCouncilMoveSheet(BuildContext context) async {
    final w = controller.wallet;
    final moveOut = w.councilTaxSavingsPence >= w.availableCashbackPence &&
        w.councilTaxSavingsPence > 0;
    await _showTransferSheet(
      context,
      controller: controller,
      title: moveOut
          ? 'Move Council savings to General Wallet'
          : 'Move General cashback to Council savings',
      fromBucket: moveOut ? 'council_tax_savings' : 'available_cashback',
      toBucket: moveOut ? 'available_cashback' : 'council_tax_savings',
      maxPence: moveOut ? w.councilTaxSavingsPence : w.availableCashbackPence,
      helper:
          'Internal ledger transfer between Council Tax Savings and General Wallet. Never counts as new earnings.',
      allowDirectionFlip: true,
      otherMaxPence:
          moveOut ? w.availableCashbackPence : w.councilTaxSavingsPence,
    );
  }

  Future<void> _openManualRecordSheet(BuildContext context) async {
    final amtCtrl = TextEditingController(text: '50.00');
    final refCtrl = TextEditingController();
    final today = DateTime.now().toIso8601String().split('T').first;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Record manual council payment',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            const HnfDemoNoticeBanner(
              text:
                  'Self-reported record only. This NEVER debits your wallet and does not alter your verified ledger balance.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amtCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Amount paid externally (GBP)',
                prefixText: '£ ',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: refCtrl,
              decoration: const InputDecoration(
                labelText: 'Bank / council payment reference (optional)',
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                onPressed: () async {
                  final pence =
                      ((double.tryParse(amtCtrl.text) ?? 0) * 100).round();
                  if (pence <= 0) return;
                  Navigator.of(ctx).pop();
                  final res = await controller.recordCouncilManualPayment(
                    amountPence: pence,
                    paymentDate: today,
                    reference: refCtrl.text.trim(),
                  );
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        res.ok
                            ? 'Manual payment recorded (no wallet debit).'
                            : (res.error ?? 'Could not record payment'),
                      ),
                    ),
                  );
                },
                child: const Text('Save self-reported record'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// UC04 — CHARITY CASHBACK WALLET TAB
// =============================================================================
class _CharityGivingTab extends StatefulWidget {
  const _CharityGivingTab({
    required this.controller,
    required this.onOpenPreferences,
  });

  final HnfRewardsController controller;
  final VoidCallback onOpenPreferences;

  @override
  State<_CharityGivingTab> createState() => _CharityGivingTabState();
}

class _CharityGivingTabState extends State<_CharityGivingTab> {
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.controller.searchCharities('');
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    final ch = widget.controller.walletOverview.charity;
    final directory = widget.controller.activeCharities;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: c.heroGradient,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Total committed to charities',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                HnfMoney.format(ch.committedPence),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 36,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 18,
                runSpacing: 6,
                children: [
                  _WhiteStat(
                    label: 'Paid to charity',
                    value: HnfMoney.format(ch.paidPence),
                  ),
                  _WhiteStat(
                    label: 'Awaiting payout',
                    value: HnfMoney.format(ch.awaitingPayoutPence),
                  ),
                  _WhiteStat(
                    label: 'Pending orders',
                    value: HnfMoney.format(ch.pendingPence),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const HnfDemoNoticeBanner(
          text:
              'Confirmed charity donations are irrevocable and cannot be withdrawn or transferred. Not Gift Aid eligible and no tax receipt is issued.',
        ),
        const SizedBox(height: 12),
        if (ch.selectedCharity != null) ...[
          HnfSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Active charity destination',
                  style: TextStyle(
                    color: c.inkMuted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  ch.selectedCharity!.name,
                  style: TextStyle(
                    color: c.ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Reg #${ch.selectedCharity!.registrationNumber} · ${ch.selectedCharity!.category}',
                  style: TextStyle(color: c.inkMuted, fontSize: 12),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                  onPressed: widget.onOpenPreferences,
                  child: const Text('Switch back to My Wallet'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        Text(
          'HNF Charity Directory',
          style: TextStyle(
            color: c.ink,
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _searchCtrl,
          decoration: const InputDecoration(
            hintText: 'Search active charities…',
            prefixIcon: Icon(Icons.search_rounded),
          ),
          onChanged: (q) => widget.controller.searchCharities(q),
        ),
        const SizedBox(height: 10),
        if (directory.isEmpty)
          HnfSurfaceCard(
            child: Text(
              'No active charities are published in the directory yet. Super Admin can publish charities under Subscriptions & Charities.',
              style: TextStyle(color: c.inkMuted, fontSize: 12.5),
            ),
          )
        else
          for (final item in directory)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: HnfSurfaceCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.name,
                            style: TextStyle(
                              color: c.ink,
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                        if (ch.selectedCharity?.id == item.id)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: c.cashbackMint,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              'Selected',
                              style: TextStyle(
                                color: c.cashbackGreen,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Reg #${item.registrationNumber} · ${item.category}',
                      style: TextStyle(color: c.inkMuted, fontSize: 11.5),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.summary,
                      style: TextStyle(color: c.inkMuted, fontSize: 12.5),
                    ),
                    if (ch.selectedCharity?.id != item.id) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: FilledButton(
                          onPressed: () => _confirmCharityOptIn(context, item),
                          child: const Text('Donate future cashback here'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        if (ch.donations.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            'Donation history',
            style: TextStyle(
              color: c.ink,
              fontWeight: FontWeight.w700,
              fontSize: 14.5,
            ),
          ),
          const SizedBox(height: 8),
          for (final d in ch.donations.take(10))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: HnfSurfaceCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${d.charityName} · ${d.brandName}',
                            style: TextStyle(
                              color: c.ink,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            'Status: ${d.status.replaceAll('_', ' ')}${d.settlementRef != null ? ' · ${d.settlementRef}' : ''}',
                            style: TextStyle(color: c.inkMuted, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      HnfMoney.format(d.amountPence),
                      style: TextStyle(
                        color: c.cashbackGreen,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }

  Future<void> _confirmCharityOptIn(
    BuildContext context,
    HnfCharityItem charity,
  ) async {
    bool accepted = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('Support ${charity.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '100% of your future confirmed buyer cashback will be irrevocably committed to this charity. Earlier pending orders keep their previous destination, and your personal wallet cash is never touched.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: accepted,
                onChanged: (v) => setState(() => accepted = v ?? false),
                title: const Text(
                  'I understand donations are irrevocable and not eligible for Gift Aid or a tax receipt.',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: accepted
                  ? () async {
                      Navigator.of(ctx).pop();
                      final res =
                          await widget.controller.updateCashbackPreference(
                        destination: HnfCashbackDestination.charity,
                        destinationId: charity.id,
                        consentAccepted: true,
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            res.ok
                                ? 'Future cashback now supports ${charity.name}.'
                                : (res.error ?? 'Could not update charity'),
                          ),
                        ),
                      );
                    }
                  : null,
              child: const Text('Confirm opt-in'),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// UC05 — HONEY & GHEE WHITE-LABEL RETAILER WALLET TAB
// =============================================================================
class _HoneyGheeRetailerTab extends StatelessWidget {
  const _HoneyGheeRetailerTab({
    required this.controller,
    required this.onOpenPreferences,
  });

  final HnfRewardsController controller;
  final VoidCallback onOpenPreferences;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    final ret = controller.walletOverview.retailer;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: c.heroGradient,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Available at ${ret.merchantName}',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                HnfMoney.format(ret.retailerRewardsPence),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 36,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Restricted to ${ret.merchantName} in-store purchases only. Cannot be cashed out or transferred.',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.88),
                  fontSize: 12,
                ),
              ),
              if (ret.pendingCashbackPence > 0) ...[
                const SizedBox(height: 8),
                _WhiteStat(
                  label: 'Pending shop rewards',
                  value: HnfMoney.format(ret.pendingCashbackPence),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (!ret.optedIn) ...[
          HnfSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Earn ${ret.merchantName} rewards everywhere',
                  style: TextStyle(
                    color: c.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Opt in to direct 100% of future confirmed buyer cashback into your ${ret.merchantName} Wallet. You can opt back out to Cash Wallet anytime while keeping existing shop rewards spendable in-store.',
                  style: TextStyle(color: c.inkMuted, fontSize: 12.5, height: 1.4),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton(
                    onPressed: () => _confirmRetailerOptIn(context, ret),
                    child: Text('Route cashback to ${ret.merchantName}'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton.icon(
            icon: const Icon(Icons.qr_code_2_rounded),
            label: const Text('Show Member QR at Till'),
            onPressed: () => _openMemberQrSheet(context, ret),
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
          onPressed: onOpenPreferences,
          child: const Text('Cashback destination preferences'),
        ),
        if (ret.pendingRequests.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Awaiting your till approval',
            style: TextStyle(
              color: c.ink,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 8),
          for (final req in ret.pendingRequests)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _PendingRetailerBillCard(
                controller: controller,
                item: req,
                availableRewardsPence: ret.retailerRewardsPence,
              ),
            ),
        ],
        if (ret.history.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'In-store redemption history',
            style: TextStyle(
              color: c.ink,
              fontWeight: FontWeight.w700,
              fontSize: 14.5,
            ),
          ),
          const SizedBox(height: 8),
          for (final item in ret.history.take(8))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: HnfSurfaceCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${item.merchantName} · Bill ${HnfMoney.format(item.billAmountPence)}',
                            style: TextStyle(
                              color: c.ink,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            'Status: ${item.status.replaceAll('_', ' ')}${item.receiptRef != null ? ' · ${item.receiptRef}' : ''}',
                            style: TextStyle(color: c.inkMuted, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      HnfMoney.format(item.redeemAmountPence),
                      style: TextStyle(
                        color: c.ink,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }

  Future<void> _confirmRetailerOptIn(
    BuildContext context,
    HnfRetailerOverview ret,
  ) async {
    bool accepted = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('Activate ${ret.merchantName} Wallet'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Future confirmed cashback from any gift card purchase will be added to your ${ret.merchantName} Wallet. Shop rewards can only be spent at ${ret.merchantName} and cannot be withdrawn or transferred to cash.',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: accepted,
                onChanged: (v) => setState(() => accepted = v ?? false),
                title: const Text(
                  'I understand these rewards are restricted to this retailer.',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: accepted
                  ? () async {
                      Navigator.of(ctx).pop();
                      final res = await controller.updateCashbackPreference(
                        destination: HnfCashbackDestination.retailer,
                        destinationId: ret.merchantId,
                        consentAccepted: true,
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            res.ok
                                ? 'Future cashback routed to ${ret.merchantName} Wallet.'
                                : (res.error ?? 'Could not opt in'),
                          ),
                        ),
                      );
                    }
                  : null,
              child: const Text('Confirm'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openMemberQrSheet(
    BuildContext context,
    HnfRetailerOverview ret,
  ) async {
    final inheritedTheme = Theme.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => Theme(
        data: inheritedTheme,
        child: _MemberQrSheet(
          controller: controller,
          merchantId: ret.merchantId,
          merchantName: ret.merchantName,
        ),
      ),
    );
  }
}

class _MemberQrSheet extends StatefulWidget {
  const _MemberQrSheet({
    required this.controller,
    required this.merchantId,
    required this.merchantName,
  });

  final HnfRewardsController controller;
  final String? merchantId;
  final String merchantName;

  @override
  State<_MemberQrSheet> createState() => _MemberQrSheetState();
}

class _MemberQrSheetState extends State<_MemberQrSheet> {
  String? _token;
  int _remaining = 90;
  String? _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    _timer?.cancel();
    setState(() {
      _token = null;
      _error = null;
    });
    final res = await widget.controller.issueMemberQrToken(
      merchantId: widget.merchantId,
      ttlSeconds: 90,
    );
    if (!mounted) return;
    if (!res.ok) {
      setState(() => _error = res.error ?? 'Unable to generate member QR');
      return;
    }
    setState(() {
      _token = res.data?['member_token'] as String?;
      _remaining = (res.data?['ttl_seconds'] as num?)?.toInt() ?? 90;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_remaining <= 1) {
        t.cancel();
        _refresh();
      } else {
        setState(() => _remaining--);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${widget.merchantName} Member QR',
            style: TextStyle(
              color: c.ink,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Identifies your account at the till. Showing this QR NEVER authorises payment — you will review and approve the bill first.',
            textAlign: TextAlign.center,
            style: TextStyle(color: c.inkMuted, fontSize: 12.5),
          ),
          const SizedBox(height: 16),
          if (_error != null)
            Text(_error!, style: TextStyle(color: c.dangerRed))
          else if (_token == null)
            const Padding(
              padding: EdgeInsets.all(28),
              child: CircularProgressIndicator(),
            )
          else ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: c.border),
              ),
              child: QrImageView(
                data: _token!,
                size: 196,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Refreshes in ${_remaining}s · Signed MBR token',
              style: TextStyle(
                color: c.primary,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Refresh QR & check pending till bill'),
              onPressed: () async {
                await widget.controller.refreshWalletOverview();
                await _refresh();
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingRetailerBillCard extends StatefulWidget {
  const _PendingRetailerBillCard({
    required this.controller,
    required this.item,
    required this.availableRewardsPence,
  });

  final HnfRewardsController controller;
  final HnfRetailerRedemptionItem item;
  final int availableRewardsPence;

  @override
  State<_PendingRetailerBillCard> createState() =>
      _PendingRetailerBillCardState();
}

class _PendingRetailerBillCardState extends State<_PendingRetailerBillCard> {
  late int _redeemPence;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _redeemPence = widget.item.billAmountPence < widget.availableRewardsPence
        ? widget.item.billAmountPence
        : widget.availableRewardsPence;
  }

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    final maxAllowed = widget.item.billAmountPence < widget.availableRewardsPence
        ? widget.item.billAmountPence
        : widget.availableRewardsPence;
    final otherTender = (widget.item.billAmountPence - _redeemPence).clamp(
      0,
      widget.item.billAmountPence,
    );
    final isAwaiting = widget.item.status == 'awaiting_authorisation';

    return HnfSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HnfKeyValueRow(
            label: 'Merchant',
            value: widget.item.merchantName,
            bold: true,
          ),
          HnfKeyValueRow(
            label: 'Read-only till bill',
            value: HnfMoney.format(widget.item.billAmountPence),
            bold: true,
          ),
          HnfKeyValueRow(
            label: 'Redeem from rewards',
            value: HnfMoney.format(_redeemPence),
            valueColor: c.cashbackGreen,
          ),
          HnfKeyValueRow(
            label: 'Pay by other tender at till',
            value: HnfMoney.format(otherTender),
          ),
          if (isAwaiting && maxAllowed > 100) ...[
            Slider(
              min: 100,
              max: maxAllowed.toDouble(),
              value: _redeemPence.clamp(100, maxAllowed).toDouble(),
              onChanged: (v) => setState(() => _redeemPence = v.round()),
            ),
          ],
          const SizedBox(height: 8),
          if (isAwaiting)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : () => _respond(false),
                    child: const Text('Decline'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed:
                        _busy || _redeemPence <= 0 ? null : () => _respond(true),
                    child: const Text('Approve & reserve'),
                  ),
                ),
              ],
            )
          else
            Text(
              'Reserved — waiting for cashier to commit sale.',
              style: TextStyle(
                color: c.warningAmber,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _respond(bool approve) async {
    setState(() => _busy = true);
    final res = await widget.controller.authoriseRetailerRedemption(
      redemptionId: widget.item.id,
      approve: approve,
      redeemAmountPence: approve ? _redeemPence : null,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          res.ok
              ? (approve
                  ? 'Rewards reserved — tell cashier to complete the sale.'
                  : 'Till request declined.')
              : (res.error ?? 'Failed to respond'),
        ),
      ),
    );
  }
}

// =============================================================================
// SHARED PREFERENCES SHEET, TRANSFER SHEET & REAL LEDGER GRAPH PAINTER
// =============================================================================
class _CashbackPreferencesSheet extends StatefulWidget {
  const _CashbackPreferencesSheet({
    required this.controller,
    required this.appKey,
  });

  final HnfRewardsController controller;
  final HnfAppKey appKey;

  @override
  State<_CashbackPreferencesSheet> createState() =>
      _CashbackPreferencesSheetState();
}

class _CashbackPreferencesSheetState extends State<_CashbackPreferencesSheet> {
  late HnfCashbackDestination _selected;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selected = widget.controller.walletOverview.destination;
  }

  HnfCashbackDestination _specialDestForApp() {
    return switch (widget.appKey) {
      HnfAppKey.saalaiTv || HnfAppKey.thirai || HnfAppKey.redCherry =>
        HnfCashbackDestination.subscription,
      HnfAppKey.hillingdonRewards => HnfCashbackDestination.council,
      HnfAppKey.charityRewards => HnfCashbackDestination.charity,
      HnfAppKey.honeyAndGhee => HnfCashbackDestination.retailer,
      HnfAppKey.ddPoints => HnfCashbackDestination.normal,
    };
  }

  String _specialTitle(HnfCashbackDestination special) {
    if (widget.appKey == HnfAppKey.redCherry &&
        special == HnfCashbackDestination.subscription) {
      return 'Subscription (Deal Swipes Pass · £2/mo)';
    }
    return special.label;
  }

  String _specialSubtitle(
    HnfCashbackDestination special,
    HnfWalletOverview ov,
  ) {
    if (widget.appKey == HnfAppKey.redCherry &&
        special == HnfCashbackDestination.subscription) {
      return 'After 100 free swipes, every £2.00 cashback automatically subscribes & extends +1 month';
    }
    if (special == HnfCashbackDestination.charity &&
        ov.charity.selectedCharity == null) {
      return 'Select a charity in the Charity Giving tab first';
    }
    return 'Direct 100% of future confirmed buyer cashback here';
  }

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    final special = _specialDestForApp();
    final ov = widget.controller.walletOverview;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Future cashback destination',
            style: TextStyle(
              color: c.ink,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Applies to NEW purchases only. Existing balances and pending orders are never moved or altered.',
            style: TextStyle(color: c.inkMuted, fontSize: 12.5),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: c.dangerRed, fontSize: 12.5)),
          ],
          const SizedBox(height: 12),
          RadioGroup<HnfCashbackDestination>(
            groupValue: _selected,
            onChanged: (v) {
              if (v != null) setState(() => _selected = v);
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const RadioListTile<HnfCashbackDestination>(
                  value: HnfCashbackDestination.normal,
                  title: Text('Personal Cash / Normal Wallet'),
                  subtitle: Text('Available to spend on gift cards or withdraw'),
                ),
                if (special != HnfCashbackDestination.normal)
                  RadioListTile<HnfCashbackDestination>(
                    value: special,
                    title: Text(_specialTitle(special)),
                    subtitle: Text(_specialSubtitle(special, ov)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(_busy ? 'Saving…' : 'Save cashback preference'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final ov = widget.controller.walletOverview;
    String? destId;
    if (_selected == HnfCashbackDestination.charity) {
      destId = ov.charity.selectedCharity?.id;
    } else if (_selected == HnfCashbackDestination.retailer) {
      destId = ov.retailer.merchantId;
    }
    final res = await widget.controller.updateCashbackPreference(
      destination: _selected,
      destinationId: destId,
      consentAccepted: true,
    );
    if (!mounted) return;
    if (!res.ok) {
      setState(() {
        _busy = false;
        _error = res.error ?? 'Could not update preference';
      });
      return;
    }
    Navigator.of(context).pop();
  }
}

Future<void> _showTransferSheet(
  BuildContext context, {
  required HnfRewardsController controller,
  required String title,
  required String fromBucket,
  required String toBucket,
  required int maxPence,
  required String helper,
  bool allowDirectionFlip = false,
  int otherMaxPence = 0,
}) async {
  var from = fromBucket;
  var to = toBucket;
  var limit = maxPence;
  final amtCtrl = TextEditingController(
    text: limit > 0 ? (limit / 100).toStringAsFixed(2) : '',
  );
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(helper, style: const TextStyle(fontSize: 12.5)),
            if (allowDirectionFlip) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.swap_vert_rounded, size: 18),
                label: Text(
                  from == 'council_tax_savings'
                      ? 'Direction: Council Savings → General Wallet'
                      : 'Direction: General Wallet → Council Savings',
                ),
                onPressed: () {
                  setState(() {
                    final oldFrom = from;
                    from = to;
                    to = oldFrom;
                    limit = from == fromBucket ? maxPence : otherMaxPence;
                    amtCtrl.text =
                        limit > 0 ? (limit / 100).toStringAsFixed(2) : '';
                  });
                },
              ),
            ],
            const SizedBox(height: 12),
            HnfKeyValueRow(
              label: 'Available to move',
              value: HnfMoney.format(limit),
              bold: true,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: amtCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Amount to move (GBP)',
                prefixText: '£ ',
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                onPressed: limit <= 0
                    ? null
                    : () async {
                        final pence =
                            ((double.tryParse(amtCtrl.text) ?? 0) * 100)
                                .round();
                        if (pence <= 0 || pence > limit) return;
                        Navigator.of(ctx).pop();
                        final res = await controller.transferWalletBucket(
                          fromBucket: from,
                          toBucket: to,
                          amountPence: pence,
                        );
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              res.ok
                                  ? 'Moved ${HnfMoney.format(pence)} successfully.'
                                  : (res.error ?? 'Transfer failed'),
                            ),
                          ),
                        );
                      },
                child: const Text('Confirm transfer'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _WhiteStat extends StatelessWidget {
  const _WhiteStat({required this.label, required this.value});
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
            fontSize: 11,
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _LedgerDecliningGraphPainter extends CustomPainter {
  const _LedgerDecliningGraphPainter({
    required this.points,
    required this.maxTargetPence,
    required this.lineColor,
    required this.gridColor,
  });

  final List<HnfGraphPoint> points;
  final int maxTargetPence;
  final Color lineColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (final frac in const [0.14, 0.52, 0.90]) {
      canvas.drawLine(
        Offset(0, size.height * frac),
        Offset(size.width, size.height * frac),
        grid,
      );
    }
    final denom = maxTargetPence > 0 ? maxTargetPence.toDouble() : 10000.0;
    final series = points.isEmpty
        ? const [
            HnfGraphPoint(date: '', savingsPence: 0, remainingPence: 10000, label: 'Start'),
            HnfGraphPoint(date: '', savingsPence: 0, remainingPence: 10000, label: 'Now'),
          ]
        : (points.length == 1 ? [points.first, points.first] : points);

    final path = Path();
    Offset lastPt = Offset.zero;
    for (var i = 0; i < series.length; i++) {
      final frac = (series[i].remainingPence / denom).clamp(0.0, 1.0);
      final x = size.width * (i / (series.length - 1));
      final y = size.height * (0.14 + (1.0 - frac) * 0.76);
      final pt = Offset(x, y);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
      lastPt = pt;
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
    canvas.drawCircle(
      Offset((lastPt.dx - 4).clamp(4.0, size.width - 4.0), lastPt.dy),
      5,
      Paint()..color = lineColor,
    );
  }

  @override
  bool shouldRepaint(covariant _LedgerDecliningGraphPainter old) =>
      old.points != points ||
      old.maxTargetPence != maxTargetPence ||
      old.lineColor != lineColor;
}

// =============================================================================
// RED CHERRY SUBSCRIPTION TAB (£2.00 / month Auto-Subscribe after 100 Free Swipes)
// =============================================================================
class _RedCherrySubscriptionTab extends StatefulWidget {
  const _RedCherrySubscriptionTab({
    required this.controller,
    required this.onBrowseBrands,
    required this.onOpenPreferences,
  });

  final HnfRewardsController controller;
  final VoidCallback onBrowseBrands;
  final VoidCallback onOpenPreferences;

  @override
  State<_RedCherrySubscriptionTab> createState() =>
      _RedCherrySubscriptionTabState();
}

class _RedCherrySubscriptionTabState extends State<_RedCherrySubscriptionTab> {
  bool _redeeming = false;

  String _formatDate(DateTime dt) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  Future<void> _toggleAutoSubscribe(bool enabled) async {
    final res = await widget.controller.updateCashbackPreference(
      destination: enabled
          ? HnfCashbackDestination.subscription
          : HnfCashbackDestination.normal,
      consentAccepted: true,
    );
    if (!mounted) return;
    if (!res.ok && res.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.error!)),
      );
    }
  }

  Future<void> _redeemNow(HnfHostSubscriptionBridge bridge) async {
    if (_redeeming) return;
    setState(() => _redeeming = true);
    try {
      final result = await bridge.redeemMonthNow();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor:
              result.ok ? const Color(0xFF059669) : const Color(0xFFDC2626),
          content: Text(result.message),
        ),
      );
    } finally {
      if (mounted) setState(() => _redeeming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bridge = widget.controller.hostSubscriptionBridge;
    if (bridge == null) {
      return _buildBody(
        context,
        HnfHostSubscriptionSnapshot(
          eligibleCashbackPence: widget.controller.wallet.subscriptionSavingsPence,
          autoSubscribeEnabled: widget.controller.walletOverview.destination ==
              HnfCashbackDestination.subscription,
        ),
        null,
      );
    }

    return ValueListenableBuilder<HnfHostSubscriptionSnapshot>(
      valueListenable: bridge.statusListenable,
      builder: (context, snap, _) => _buildBody(context, snap, bridge),
    );
  }

  Widget _buildBody(
    BuildContext context,
    HnfHostSubscriptionSnapshot snap,
    HnfHostSubscriptionBridge? bridge,
  ) {
    final c = HnfRewardsColors.of(context);
    final w = widget.controller.wallet;
    // Strict bucket isolation: Subscription tab tracks ONLY Subscription wallet
    // cashback (never Normal Wallet balance).
    final int liveCashbackPence =
        bridge != null ? snap.eligibleCashbackPence : w.subscriptionSavingsPence;
    final int pricePence = snap.monthlyPricePence;
    final double progress = pricePence > 0
        ? (liveCashbackPence / pricePence).clamp(0.0, 1.0)
        : 0.0;
    final int remainingPence = (pricePence - liveCashbackPence).clamp(0, pricePence);
    final bool canRedeemNow = liveCashbackPence >= pricePence;

    final String statusPill = snap.isSubscribed
        ? 'ACTIVE · ${snap.daysRemaining} DAY${snap.daysRemaining == 1 ? '' : 'S'} LEFT'
        : (snap.freeSwipesFinished
            ? '${snap.freeSwipeLimit}/${snap.freeSwipeLimit} FREE SWIPES USED'
            : '${snap.remainingFreeSwipes} OF ${snap.freeSwipeLimit} FREE SWIPES LEFT');

    final String progressSubtitle = !snap.autoSubscribeEnabled
        ? 'Future cashback is currently routed to Normal Wallet. Switch ON below (or tap Change → Subscription) to collect ${HnfMoney.format(pricePence)} here for auto-subscription.'
        : (snap.isSubscribed
            ? (remainingPence == 0
                ? '£${(liveCashbackPence / 100).toStringAsFixed(2)} ready — automatically extending your next month!'
                : 'Active${snap.expiresAt != null ? ' until ${_formatDate(snap.expiresAt!)}' : ''}. Collect ${HnfMoney.format(remainingPence)} more Subscription cashback to auto-add another month.')
            : (snap.freeSwipesFinished
                ? (remainingPence == 0
                    ? '100 free swipes finished & £2.00 ready — activating 1 month now!'
                    : '100 free swipes finished. Collect ${HnfMoney.format(remainingPence)} more Subscription cashback to auto-subscribe for 1 month!')
                : 'Enjoy your ${snap.remainingFreeSwipes} free swipes left. Once 100 finish, every ${HnfMoney.format(pricePence)} collected in Subscription auto-subscribes +1 month.'));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
      children: [
        // Hero Subscription Cashback Card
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
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            snap.isSubscribed
                                ? Icons.verified_rounded
                                : Icons.workspace_premium_rounded,
                            color: Colors.white,
                            size: 14,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              statusPill,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '${snap.planName} · ${HnfMoney.format(pricePence)}/mo',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.92),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: 8,
                runSpacing: 2,
                children: [
                  Text(
                    HnfMoney.format(liveCashbackPence),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Text(
                      '/ ${HnfMoney.format(pricePence)} for next month',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 8,
                  backgroundColor: Colors.white.withValues(alpha: 0.22),
                  valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                progressSubtitle,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.92),
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _SubMiniStat(
                      label: 'Months funded',
                      value: '${snap.monthsFundedByCashback}',
                    ),
                  ),
                  Expanded(
                    child: _SubMiniStat(
                      label: 'Cashback applied',
                      value: HnfMoney.format(snap.totalCashbackAppliedPence),
                    ),
                  ),
                  Expanded(
                    child: _SubMiniStat(
                      label: 'Valid until',
                      value: snap.isSubscribed && snap.expiresAt != null
                          ? _formatDate(snap.expiresAt!)
                          : 'Not active',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Auto-Subscribe Toggle + How It Works Card
        HnfSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: c.primaryTint,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.autorenew_rounded,
                      color: c.primary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Auto-Subscribe with Cashback',
                          style: TextStyle(
                            color: c.ink,
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          snap.autoSubscribeEnabled
                              ? 'ON · Every ${HnfMoney.format(pricePence)} auto-adds +1 month'
                              : 'OFF · Cashback stays in Normal Wallet',
                          style: TextStyle(
                            color: c.inkMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch.adaptive(
                    value: snap.autoSubscribeEnabled,
                    activeTrackColor: c.primary,
                    onChanged: _toggleAutoSubscribe,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Divider(color: c.border, height: 1),
              const SizedBox(height: 12),
              _HowItWorksRow(
                step: '1',
                text:
                    'Use your first ${snap.freeSwipeLimit} free reel deal swipes (${snap.freeSwipesUsed}/${snap.freeSwipeLimit} used).',
                done: snap.freeSwipesFinished,
              ),
              const SizedBox(height: 8),
              _HowItWorksRow(
                step: '2',
                text:
                    'After ${snap.freeSwipeLimit} free swipes finish, collecting ${HnfMoney.format(pricePence)} cashback immediately activates 1 Month Unlimited Deal Swipes.',
                done: snap.monthsFundedByCashback >= 1 || snap.isSubscribed,
              ),
              const SizedBox(height: 8),
              _HowItWorksRow(
                step: '3',
                text:
                    'Collect ${HnfMoney.format(pricePence)} cashback again and your subscription automatically extends by another month (+30 days)!',
                done: snap.monthsFundedByCashback >= 2,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Primary CTAs
        if (bridge != null && canRedeemNow) ...[
          SizedBox(
            width: double.infinity,
            height: 50,
            child: FilledButton.icon(
              icon: (_redeeming || snap.isProcessing)
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.bolt_rounded),
              label: Text(
                snap.isSubscribed
                    ? 'Extend +1 Month (${HnfMoney.format(pricePence)} Cashback)'
                    : 'Activate 1 Month (${HnfMoney.format(pricePence)} Cashback)',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onPressed:
                  (_redeeming || snap.isProcessing) ? null : () => _redeemNow(bridge),
            ),
          ),
          const SizedBox(height: 10),
        ],
        SizedBox(
          width: double.infinity,
          height: 48,
          child: FilledButton.icon(
            style: canRedeemNow
                ? FilledButton.styleFrom(
                    backgroundColor: c.surfaceMuted,
                    foregroundColor: c.ink,
                  )
                : null,
            icon: const Icon(Icons.card_giftcard_rounded),
            label: const Text('Shop Gift Cards to Earn Cashback'),
            onPressed: widget.onBrowseBrands,
          ),
        ),
        if (bridge?.onOpenPassSheet != null) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.workspace_premium_outlined),
              label: const Text('Open Deal Swipes Pass'),
              onPressed: bridge!.onOpenPassSheet,
            ),
          ),
        ],
        const SizedBox(height: 14),

        // Auto-Subscription History Card
        HnfSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Cashback subscription history',
                style: TextStyle(
                  color: c.ink,
                  fontWeight: FontWeight.w700,
                  fontSize: 14.5,
                ),
              ),
              const SizedBox(height: 8),
              if (snap.events.isEmpty)
                Text(
                  'No cashback-funded months yet. Once you finish ${snap.freeSwipeLimit} free swipes and collect ${HnfMoney.format(pricePence)} cashback, each auto-activated month appears here.',
                  style: TextStyle(color: c.inkMuted, fontSize: 12.5, height: 1.35),
                )
              else
                for (final ev in snap.events) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.check_circle_rounded,
                            color: Color(0xFF059669),
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                ev.title,
                                style: TextStyle(
                                  color: c.ink,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                ev.newExpiryDate != null
                                    ? 'Valid until ${_formatDate(ev.newExpiryDate!)}'
                                    : _formatDate(ev.createdAt),
                                style: TextStyle(
                                  color: c.inkMuted,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '-${HnfMoney.format(ev.amountPence)}',
                          style: TextStyle(
                            color: c.primary,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SubMiniStat extends StatelessWidget {
  const _SubMiniStat({required this.label, required this.value});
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
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _HowItWorksRow extends StatelessWidget {
  const _HowItWorksRow({
    required this.step,
    required this.text,
    required this.done,
  });

  final String step;
  final String text;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? const Color(0xFF059669) : c.primaryTint,
          ),
          child: done
              ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
              : Text(
                  step,
                  style: TextStyle(
                    color: c.primary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: c.ink,
              fontSize: 12.5,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}
