import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/voucher_models.dart';
import '../state/hnf_rewards_controller.dart';
import '../theme/hnf_rewards_theme.dart';
import '../widgets/barcode_qr_painter.dart';
import '../widgets/brand_logo_view.dart';
import '../widgets/common_widgets.dart';

/// Screen 16 — My gift cards (All / Active / Used / Expired).
class HnfMyCardsScreen extends StatefulWidget {
  const HnfMyCardsScreen({
    super.key,
    required this.controller,
    required this.onBrowseBrands,
    this.showBackButton = false,
  });

  final HnfRewardsController controller;
  final VoidCallback onBrowseBrands;
  final bool showBackButton;

  @override
  State<HnfMyCardsScreen> createState() => _HnfMyCardsScreenState();
}

class _HnfMyCardsScreenState extends State<HnfMyCardsScreen> {
  String _filter = 'All';

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final cards = widget.controller.giftCards.where((card) {
          return switch (_filter) {
            'Active' => card.status == HnfGiftCardStatus.active ||
                card.status == HnfGiftCardStatus.partiallyUsed,
            'Used' => card.status == HnfGiftCardStatus.used,
            'Expired' => card.status == HnfGiftCardStatus.expired,
            _ => true,
          };
        }).toList();

        return Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: widget.showBackButton,
            title: const Text('My Cards'),
          ),
          body: Column(
            children: [
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  children: [
                    for (final tab in const ['All', 'Active', 'Used', 'Expired'])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(tab),
                          selected: _filter == tab,
                          onSelected: (_) => setState(() => _filter = tab),
                          selectedColor: c.primary,
                          labelStyle: TextStyle(
                            color: _filter == tab ? Colors.white : c.inkSecondary,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                          showCheckmark: false,
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: cards.isEmpty
                    ? HnfEmptyState(
                        icon: Icons.credit_card_off_outlined,
                        title: 'No gift cards here',
                        subtitle:
                            'Purchased national and local vouchers appear here with secure codes and redemption history.',
                        actionLabel: 'Browse brands',
                        onAction: widget.onBrowseBrands,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
                        itemCount: cards.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, i) {
                          final card = cards[i];
                          final isUsable = card.remainingBalancePence > 0 &&
                              !card.isExpired;
                          return HnfSurfaceCard(
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => HnfVoucherDetailScreen(
                                    controller: widget.controller,
                                    cardId: card.id,
                                  ),
                                ),
                              );
                            },
                            child: Row(
                              children: [
                                Container(
                                  width: 68,
                                  height: 48,
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: c.surfaceMuted,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  alignment: Alignment.center,
                                  child: card.isLocal
                                      ? Icon(
                                          Icons.storefront_rounded,
                                          color: c.primary,
                                        )
                                      : HnfBrandLogoView(
                                          name: card.brandName,
                                          logoKey: card.logoKey,
                                          scale: 0.72,
                                        ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        card.brandName,
                                        style: TextStyle(
                                          color: c.ink,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 15,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        card.isLocal
                                            ? 'Local merchant · QR redeem'
                                            : 'Digital gift card',
                                        style: TextStyle(
                                          color: c.inkMuted,
                                          fontSize: 12,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      HnfStatusBadge(
                                        label: card.statusLabel,
                                        foreground: isUsable
                                            ? c.cashbackGreen
                                            : c.inkMuted,
                                        background: isUsable
                                            ? c.cashbackMint
                                            : c.surfaceMuted,
                                      ),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      HnfMoney.format(
                                        card.remainingBalancePence,
                                      ),
                                      style: TextStyle(
                                        color: isUsable ? c.ink : c.inkMuted,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      'of ${HnfMoney.formatWholeOrExact(card.originalValuePence)}',
                                      style: TextStyle(
                                        color: c.inkMuted,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Screen 17 — Voucher details & masked/revealed barcode.
class HnfVoucherDetailScreen extends StatefulWidget {
  const HnfVoucherDetailScreen({
    super.key,
    required this.controller,
    required this.cardId,
  });

  final HnfRewardsController controller;
  final String cardId;

  @override
  State<HnfVoucherDetailScreen> createState() => _HnfVoucherDetailScreenState();
}

class _HnfVoucherDetailScreenState extends State<HnfVoucherDetailScreen> {
  bool _revealed = false;
  bool _revealing = false;
  String? _liveCode;
  String? _livePin;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final card = widget.controller.findCardById(widget.cardId);
        if (card == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Gift card')),
            body: const HnfEmptyState(
              icon: Icons.error_outline_rounded,
              title: 'Voucher not found',
              subtitle: 'Please return to My Cards.',
            ),
          );
        }
        final isUsable = card.remainingBalancePence > 0 && !card.isExpired;
        return Scaffold(
          appBar: AppBar(title: Text('${card.brandName} gift card')),
          bottomNavigationBar: card.isLocal && isUsable
              ? SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: FilledButton.icon(
                      icon: const Icon(Icons.qr_code_2_rounded),
                      label: const Text('Redeem at merchant'),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => HnfLocalRedemptionScreen(
                              controller: widget.controller,
                              card: card,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                )
              : null,
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              HnfSurfaceCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    if (card.isLocal)
                      Text(
                        card.brandName,
                        style: TextStyle(
                          color: c.primary,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    else
                      HnfBrandLogoView(
                        name: card.brandName,
                        logoKey: card.logoKey,
                        scale: 1.25,
                      ),
                    const SizedBox(height: 14),
                    Text(
                      'Remaining balance',
                      style: TextStyle(color: c.inkMuted, fontSize: 12.5),
                    ),
                    Text(
                      HnfMoney.format(card.remainingBalancePence),
                      style: TextStyle(
                        color: c.ink,
                        fontSize: 34,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    HnfStatusBadge(
                      label:
                          '${card.statusLabel} · Restricted to ${card.brandName}',
                      foreground: isUsable ? c.cashbackGreen : c.inkMuted,
                      background: isUsable ? c.cashbackMint : c.surfaceMuted,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              HnfSurfaceCard(
                child: Column(
                  children: [
                    HnfDemoBarcode(seed: card.demoCode),
                    const SizedBox(height: 10),
                    Builder(
                      builder: (_) {
                        final displayed = _revealed
                            ? (_liveCode ?? card.demoCode)
                            : card.maskedCode;
                        final isUrl =
                            displayed.toLowerCase().startsWith('http://') ||
                                displayed.toLowerCase().startsWith('https://');
                        return SelectableText(
                          displayed,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: c.ink,
                            fontSize: isUrl ? 12.5 : 16,
                            fontWeight: FontWeight.w700,
                            letterSpacing: isUrl ? 0 : 1.2,
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'PIN: ${_revealed ? (_livePin ?? card.demoPin) : '••••'}',
                      style: TextStyle(color: c.inkMuted, fontSize: 12.5),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        TextButton.icon(
                          onPressed: _revealing
                              ? null
                              : () async {
                                  if (_revealed) {
                                    setState(() => _revealed = false);
                                    return;
                                  }
                                  if (widget.controller.isLiveConnected &&
                                      _liveCode == null) {
                                    setState(() => _revealing = true);
                                    final dec = await widget.controller
                                        .revealLiveCard(card.id);
                                    if (!mounted) return;
                                    setState(() {
                                      _revealing = false;
                                      _liveCode = dec?.code;
                                      _livePin = dec?.pin;
                                      _revealed = true;
                                    });
                                    return;
                                  }
                                  setState(() => _revealed = true);
                                },
                          icon: Icon(
                            _revealed
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            size: 18,
                          ),
                          label: Text(
                            _revealing
                                ? 'Decrypting…'
                                : _revealed
                                    ? 'Hide code'
                                    : 'Reveal code',
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton.icon(
                          onPressed: () {
                            final toCopy = _liveCode ?? card.demoCode;
                            Clipboard.setData(ClipboardData(text: toCopy));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  _liveCode != null
                                      ? 'Voucher code copied'
                                      : 'Demo code copied to clipboard',
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy_rounded, size: 17),
                          label: const Text('Copy'),
                        ),
                      ],
                    ),
                    Text(
                      _liveCode != null
                          ? 'DECRYPTED VIA HNF BACKEND (SANDBOX)'
                          : widget.controller.isLiveConnected
                              ? 'ENCRYPTED VOUCHER · SANDBOX'
                              : 'DEMO CODE · NOT REDEEMABLE',
                      style: TextStyle(
                        color: c.inkMuted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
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
                    HnfKeyValueRow(
                      label: 'Original value',
                      value: HnfMoney.format(card.originalValuePence),
                    ),
                    HnfKeyValueRow(label: 'Expiry', value: card.expiryLabel),
                    if (card.orderRef != null)
                      HnfKeyValueRow(
                        label: 'Order reference',
                        value: card.orderRef!,
                      ),
                    const Divider(height: 18),
                    Text(
                      card.redemptionInstructions,
                      style: TextStyle(
                        color: c.inkSecondary,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Restricted gift card value cannot be cashed out or transferred across applications.',
                      style: TextStyle(color: c.inkMuted, fontSize: 11.5),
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

/// Screens 18 (Local merchant redemption QR & confirm) & 19 (Redemption receipt).
class HnfLocalRedemptionScreen extends StatefulWidget {
  const HnfLocalRedemptionScreen({
    super.key,
    required this.controller,
    required this.card,
  });

  final HnfRewardsController controller;
  final HnfGiftCard card;

  @override
  State<HnfLocalRedemptionScreen> createState() =>
      _HnfLocalRedemptionScreenState();
}

class _HnfLocalRedemptionScreenState extends State<HnfLocalRedemptionScreen> {
  late int _billPence;
  late final TextEditingController _billCtrl;
  String? _liveQrToken;
  bool _loadingQr = false;
  Timer? _pollTimer;
  Map<String, dynamic>? _pendingRequest;
  bool _responding = false;

  @override
  void initState() {
    super.initState();
    _billPence = widget.card.remainingBalancePence >= 4000
        ? 4000
        : widget.card.remainingBalancePence;
    _billCtrl = TextEditingController(text: (_billPence / 100).toStringAsFixed(2));
    if (widget.controller.isLiveConnected) {
      _loadLiveQr();
      _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) => _pollPending());
    }
  }

  Future<void> _loadLiveQr() async {
    setState(() => _loadingQr = true);
    final tok = await widget.controller.requestLiveRedemptionQr(widget.card.id);
    if (!mounted) return;
    setState(() {
      _loadingQr = false;
      _liveQrToken = tok;
    });
  }

  Future<void> _pollPending() async {
    if (!mounted || _responding || !widget.controller.isLiveConnected) return;
    final list = await widget.controller.fetchPendingMerchantPayments();
    if (!mounted) return;
    final match = list.where((m) => m['card_id'] == widget.card.id).toList();
    setState(() => _pendingRequest = match.isNotEmpty ? match.first : (list.isNotEmpty ? list.first : null));
  }

  Future<void> _respondPending(bool approve) async {
    final req = _pendingRequest;
    if (req == null) return;
    setState(() => _responding = true);
    final res = await widget.controller.respondMerchantPayment(
      req['transaction_id'] as String,
      approve: approve,
    );
    if (!mounted) return;
    setState(() => _responding = false);
    if (res == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not reach backend to complete request')),
      );
      return;
    }
    if (approve && res['status'] == 'completed') {
      _pollTimer?.cancel();
      final redeemed = (res['redeemed_amount_pence'] as num?)?.toInt() ?? 0;
      final remaining = (res['remaining_gift_card_balance_pence'] as num?)?.toInt() ?? 0;
      final receipt = HnfRedemptionReceipt(
        receiptRef: res['receipt_ref'] as String? ?? 'R-LIVE',
        merchantName: req['merchant_name'] as String? ?? widget.card.brandName,
        branchName: 'Live terminal',
        originalValuePence: remaining + redeemed,
        redeemedPence: redeemed,
        remainingPence: remaining,
        completedAt: DateTime.now(),
        tokenNonce: _liveQrToken ?? 'live',
      );
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => _RedemptionReceiptScreen(receipt: receipt),
        ),
      );
    } else {
      setState(() => _pendingRequest = null);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Payment request declined')),
      );
      _loadLiveQr();
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _billCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    final isLive = widget.controller.isLiveConnected;
    final bal = widget.card.remainingBalancePence;
    final redeemPence = _billPence.clamp(0, bal);
    final remainingCard = bal - redeemPence;
    final remainingBill = (_billPence - redeemPence).clamp(0, 99999999);
    final qrData = _liveQrToken ?? 'RDM.demo-${widget.card.id}.9999999999.demo-sig';

    return Scaffold(
      appBar: AppBar(title: const Text('Local redemption')),
      bottomNavigationBar: isLive
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  onPressed: redeemPence > 0
                      ? () {
                          final receipt = widget.controller.redeemLocalCard(
                            cardId: widget.card.id,
                            redeemPence: redeemPence,
                          );
                          if (receipt == null) return;
                          Navigator.of(context).pushReplacement(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  _RedemptionReceiptScreen(receipt: receipt),
                            ),
                          );
                        }
                      : null,
                  child: Text('Confirm ${HnfMoney.format(redeemPence)} payment'),
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_pendingRequest != null) ...[
            Container(
              padding: const EdgeInsets.all(16),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: c.primaryTint,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: c.primary, width: 1.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'AUTHORISE PAYMENT REQUEST',
                    style: TextStyle(
                      color: c.primary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${_pendingRequest!['merchant_name'] ?? widget.card.brandName} '
                    'requested ${HnfMoney.format((_pendingRequest!['redeem_amount_pence'] as num?)?.toInt() ?? 0)}',
                    style: TextStyle(
                      color: c.ink,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Bill total: ${HnfMoney.format((_pendingRequest!['bill_amount_pence'] as num?)?.toInt() ?? 0)} · '
                    'Ref: ${_pendingRequest!['external_bill_reference'] ?? '-'}',
                    style: TextStyle(color: c.inkMuted, fontSize: 12.5),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: _responding ? null : () => _respondPending(true),
                          child: Text(_responding ? 'Approving…' : 'Approve'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _responding ? null : () => _respondPending(false),
                          child: const Text('Decline'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          Center(
            child: _loadingQr
                ? const SizedBox(
                    width: 212,
                    height: 212,
                    child: Center(child: CircularProgressIndicator()),
                  )
                : HnfDemoQrCode(seed: qrData),
          ),
          const SizedBox(height: 10),
          Text(
            isLive
                ? 'Live signed RDM QR (expires in 120s)\nScan with Merchant Connect camera — approval prompt appears automatically.'
                : 'Ask cashier to scan (DigiPOS / Merchant Connect)\nShort-lived signed redemption QR · distinct from referral QR',
            textAlign: TextAlign.center,
            style: TextStyle(color: c.inkMuted, fontSize: 12),
          ),
          if (isLive) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: _loadingQr ? null : _loadLiveQr,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Refresh QR'),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: _liveQrToken == null
                      ? null
                      : () {
                          Clipboard.setData(ClipboardData(text: _liveQrToken!));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Signed RDM token copied')),
                          );
                        },
                  icon: const Icon(Icons.copy_rounded, size: 17),
                  label: const Text('Copy token'),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          HnfSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.card.brandName,
                  style: TextStyle(
                    color: c.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                Text(
                  'Voucher balance: ${HnfMoney.format(bal)}',
                  style: TextStyle(color: c.inkMuted, fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _billCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Merchant bill amount (demo simulation)',
                    prefixText: '£ ',
                  ),
                  onChanged: (v) {
                    final p = double.tryParse(v.trim()) ?? 0;
                    setState(() => _billPence = (p * 100).round());
                  },
                ),
                const SizedBox(height: 12),
                HnfKeyValueRow(
                  label: 'Voucher deduction',
                  value: HnfMoney.format(redeemPence),
                  valueColor: c.primary,
                ),
                HnfKeyValueRow(
                  label: 'Remaining voucher balance',
                  value: HnfMoney.format(remainingCard),
                ),
                if (remainingBill > 0)
                  HnfKeyValueRow(
                    label: 'Collect via other tender',
                    value: HnfMoney.format(remainingBill),
                    bold: true,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const HnfDemoNoticeBanner(
            text:
                'Partial & split tender supported. Any remaining balance stays restricted to this merchant; no second cashback is earned on redemption. Offline redemption is disabled.',
          ),
        ],
      ),
    );
  }
}

class _RedemptionReceiptScreen extends StatelessWidget {
  const _RedemptionReceiptScreen({required this.receipt});

  final HnfRedemptionReceipt receipt;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Redemption receipt')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const SizedBox(height: 20),
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: c.cashbackMint,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.check_rounded,
                  size: 42,
                  color: c.cashbackGreen,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Payment complete · ${HnfMoney.format(receipt.redeemedPence)}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: c.ink,
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '${receipt.merchantName} · ${receipt.branchName}',
                style: TextStyle(color: c.inkMuted, fontSize: 13.5),
              ),
              const SizedBox(height: 22),
              HnfSurfaceCard(
                child: Column(
                  children: [
                    HnfKeyValueRow(
                      label: 'Receipt reference',
                      value: '#${receipt.receiptRef}',
                    ),
                    HnfKeyValueRow(
                      label: 'Previous balance',
                      value: HnfMoney.format(receipt.originalValuePence),
                    ),
                    HnfKeyValueRow(
                      label: 'Redeemed',
                      value: '-${HnfMoney.format(receipt.redeemedPence)}',
                      valueColor: c.primary,
                    ),
                    const Divider(height: 16),
                    HnfKeyValueRow(
                      label: 'Remaining voucher',
                      value: HnfMoney.format(receipt.remainingPence),
                      bold: true,
                    ),
                    HnfKeyValueRow(
                      label: 'Completed at',
                      value: formatShortDate(receipt.completedAt),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Back to My Cards'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
