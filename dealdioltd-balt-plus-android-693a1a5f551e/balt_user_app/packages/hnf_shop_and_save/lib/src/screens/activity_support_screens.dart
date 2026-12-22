import 'package:flutter/material.dart';

import '../models/wallet_models.dart';
import '../state/hnf_rewards_controller.dart';
import '../theme/hnf_rewards_theme.dart';
import '../widgets/common_widgets.dart';

/// Screens 47, 48 & 49 — Activity, wallet ledger & transaction detail.
class HnfActivityScreen extends StatelessWidget {
  const HnfActivityScreen({
    super.key,
    required this.controller,
    required this.onOpenAccount,
    this.showBackButton = false,
  });

  final HnfRewardsController controller;
  final VoidCallback onOpenAccount;
  final bool showBackButton;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final entries = controller.ledger;
        return Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: showBackButton,
            title: const Text('Activity & Ledger'),
            actions: [
              IconButton(
                tooltip: 'Account & privacy',
                icon: const Icon(Icons.person_outline_rounded),
                onPressed: onOpenAccount,
              ),
            ],
          ),
          body: entries.isEmpty
              ? const HnfEmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: 'No activity yet',
                  subtitle: 'Your purchases, cashback, and redemptions will appear here.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(14),
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final e = entries[i];
                    return HnfSurfaceCard(
                      padding: const EdgeInsets.all(13),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => _TransactionDetailScreen(
                            controller: controller,
                            entry: e,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color:
                                  e.isCredit ? c.cashbackMint : c.surfaceMuted,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              e.isCredit
                                  ? Icons.arrow_downward_rounded
                                  : Icons.arrow_upward_rounded,
                              size: 18,
                              color: e.isCredit
                                  ? c.cashbackGreen
                                  : c.inkSecondary,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  e.title,
                                  style: TextStyle(
                                    color: c.ink,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  '${e.bucket.label} · ${e.status}',
                                  style: TextStyle(
                                    color: c.inkMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            HnfMoney.format(e.amountPence, signed: true),
                            style: TextStyle(
                              color: e.isCredit ? c.cashbackGreen : c.ink,
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

class _TransactionDetailScreen extends StatelessWidget {
  const _TransactionDetailScreen({
    required this.controller,
    required this.entry,
  });

  final HnfRewardsController controller;
  final HnfLedgerEntry entry;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Transaction details')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          HnfSurfaceCard(
            child: Column(
              children: [
                Text(
                  HnfMoney.format(entry.amountPence, signed: true),
                  style: TextStyle(
                    color: entry.isCredit ? c.cashbackGreen : c.ink,
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  entry.title,
                  style: TextStyle(
                    color: c.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const Divider(height: 24),
                HnfKeyValueRow(label: 'Journal ref', value: entry.journalRef),
                HnfKeyValueRow(label: 'Bucket', value: entry.bucket.label),
                HnfKeyValueRow(label: 'Status', value: entry.status),
                if (entry.orderRef != null)
                  HnfKeyValueRow(label: 'Order ref', value: entry.orderRef!),
                HnfKeyValueRow(
                  label: 'Recorded',
                  value: formatShortDate(entry.createdAt),
                ),
                const Divider(height: 18),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    entry.subtitle,
                    style: TextStyle(color: c.inkMuted, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            icon: const Icon(Icons.help_outline_rounded),
            label: const Text('Get help or request refund'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => HnfSupportScreen(
                  controller: controller,
                  initialOrderRef: entry.orderRef,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Screens 50 & 51 — Notifications & preferences.
class HnfNotificationsScreen extends StatelessWidget {
  const HnfNotificationsScreen({super.key, required this.controller});

  final HnfRewardsController controller;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final items = controller.notifications;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Notifications'),
            actions: [
              if (controller.unreadNotificationCount > 0)
                TextButton(
                  onPressed: controller.markAllNotificationsRead,
                  child: const Text('Mark read'),
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              for (final n in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: HnfSurfaceCard(
                    backgroundColor: n.isUnread ? c.primaryTint : c.surface,
                    borderColor: n.isUnread ? c.primaryBorderTint : c.border,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                n.title,
                                style: TextStyle(
                                  color: c.ink,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            Text(
                              n.timeAgo,
                              style: TextStyle(color: c.inkMuted, fontSize: 11),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          n.body,
                          style: TextStyle(
                            color: c.inkSecondary,
                            fontSize: 13,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              HnfSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Notification preferences',
                      style: TextStyle(
                        color: c.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Cashback & voucher updates'),
                      value: controller.pushCashback,
                      activeThumbColor: c.primary,
                      onChanged: (v) =>
                          controller.updateNotificationPrefs(cashback: v),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Nearby offers & rates'),
                      value: controller.pushOffers,
                      activeThumbColor: c.primary,
                      onChanged: (v) =>
                          controller.updateNotificationPrefs(offers: v),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Email receipts'),
                      value: controller.emailReceipts,
                      activeThumbColor: c.primary,
                      onChanged: (v) =>
                          controller.updateNotificationPrefs(email: v),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Screens 52, 53 & 54 — Support, refund request & ticket tracking.
class HnfSupportScreen extends StatefulWidget {
  const HnfSupportScreen({
    super.key,
    required this.controller,
    this.initialOrderRef,
  });

  final HnfRewardsController controller;
  final String? initialOrderRef;

  @override
  State<HnfSupportScreen> createState() => _HnfSupportScreenState();
}

class _HnfSupportScreenState extends State<HnfSupportScreen> {
  late final TextEditingController _orderCtrl;
  final _reasonCtrl = TextEditingController();
  String _type = 'Refund request';

  @override
  void initState() {
    super.initState();
    _orderCtrl = TextEditingController(text: widget.initialOrderRef ?? '');
  }

  @override
  void dispose() {
    _orderCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: const Text('Help & Support')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              HnfSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Submit a request',
                      style: TextStyle(
                        color: c.ink,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final t in const [
                          'Refund request',
                          'Missing cashback',
                          'Voucher issue',
                        ])
                          ChoiceChip(
                            label: Text(t),
                            selected: _type == t,
                            onSelected: (_) => setState(() => _type = t),
                            selectedColor: c.primary,
                            labelStyle: TextStyle(
                              color: _type == t ? Colors.white : c.ink,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                            showCheckmark: false,
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _orderCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Order reference (optional)',
                        hintText: 'e.g. HNF-10021',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _reasonCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Details',
                        hintText: 'Describe how we can help…',
                      ),
                    ),
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: () {
                        final msg = _reasonCtrl.text.trim();
                        if (msg.isEmpty) return;
                        final t = widget.controller.createSupportTicket(
                          type: _type,
                          subject: msg,
                          orderRef: _orderCtrl.text.trim().isEmpty
                              ? null
                              : _orderCtrl.text.trim(),
                        );
                        _reasonCtrl.clear();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Demo ticket ${t.ticketRef} created'),
                          ),
                        );
                      },
                      child: const Text('Submit demo request'),
                    ),
                  ],
                ),
              ),
              if (widget.controller.tickets.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(
                  'Your support requests',
                  style: TextStyle(
                    color: c.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 8),
                for (final t in widget.controller.tickets)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: HnfSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '${t.ticketRef} · ${t.type}',
                                style: TextStyle(
                                  color: c.ink,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              HnfStatusBadge(
                                label: t.status,
                                foreground: c.warningAmber,
                                background: c.warningBg,
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            t.subject,
                            style: TextStyle(color: c.inkSecondary, fontSize: 13),
                          ),
                        ],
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
}

/// Screen 55 — Account & privacy settings (incl. consent & GDPR deletion notice).
class HnfAccountPrivacyScreen extends StatelessWidget {
  const HnfAccountPrivacyScreen({
    super.key,
    required this.controller,
    required this.onOpenLocation,
  });

  final HnfRewardsController controller;
  final VoidCallback onOpenLocation;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    final s = controller.session;
    return Scaffold(
      appBar: AppBar(title: const Text('Account & privacy')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          HnfSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.displayName,
                  style: TextStyle(
                    color: c.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                  ),
                ),
                Text(s.maskedEmail, style: TextStyle(color: c.inkMuted)),
                const Divider(height: 20),
                HnfKeyValueRow(
                  label: 'Connected application',
                  value: controller.appKey.displayName,
                ),
                HnfKeyValueRow(
                  label: 'External customer ID',
                  value: s.externalCustomerId,
                ),
                HnfKeyValueRow(
                  label: 'Config version',
                  value: controller.config?.configVersion ?? '-',
                ),
                HnfKeyValueRow(
                  label: 'Cross-app linking',
                  value: 'Verified & authorised only',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          HnfSurfaceCard(
            onTap: onOpenLocation,
            child: const Row(
              children: [
                Icon(Icons.location_on_outlined),
                SizedBox(width: 12),
                Expanded(child: Text('Location settings')),
                Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
          const SizedBox(height: 8),
          HnfSurfaceCard(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => HnfSupportScreen(controller: controller),
              ),
            ),
            child: const Row(
              children: [
                Icon(Icons.help_outline_rounded),
                SizedBox(width: 12),
                Expanded(child: Text('Help, support & refund requests')),
                Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
          const SizedBox(height: 8),
          HnfSurfaceCard(
            child: SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Simulate offline mode (Screen 57)'),
              subtitle: const Text('Preview offline & unavailable handling'),
              value: controller.isOfflineSimulated,
              activeThumbColor: c.primary,
              onChanged: (v) {
                controller.setOfflineSimulated(v);
                if (v) Navigator.of(context).pop();
              },
            ),
          ),
          const SizedBox(height: 16),
          const HnfDemoNoticeBanner(
            text:
                'UK GDPR: Never merged by phone alone. Account deletion requests anonymise personal data while retaining legally required financial ledger records.',
          ),
        ],
      ),
    );
  }
}
