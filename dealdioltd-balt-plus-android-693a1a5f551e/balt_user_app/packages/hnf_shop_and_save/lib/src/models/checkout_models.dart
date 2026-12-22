import 'package:flutter/material.dart';

/// Separate capability flags per method (Apple Pay & Google Pay never lumped as "Card").
@immutable
class HnfPaymentMethod {
  const HnfPaymentMethod({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.providerHint,
    this.isEnabled = true,
  });

  final String id;
  final String label;
  final String subtitle;
  final IconData icon;
  final String providerHint;
  final bool isEnabled;
}

/// Locked checkout quote returned by `POST /api/v1/payments/quote`.
@immutable
class HnfCheckoutQuote {
  const HnfCheckoutQuote({
    required this.quoteId,
    required this.brandId,
    required this.brandName,
    required this.faceValuePence,
    required this.walletFundedUsedPence,
    required this.walletCashbackUsedPence,
    required this.externalShortfallPence,
    required this.estimatedCashbackPence,
    required this.cashbackPct,
    required this.cashbackDestinationLabel,
    required this.selectedMethodId,
    required this.expiresAt,
  });

  final String quoteId;
  final String brandId;
  final String brandName;
  final int faceValuePence;
  final int walletFundedUsedPence;
  final int walletCashbackUsedPence;
  final int externalShortfallPence;
  final int estimatedCashbackPence;
  final double cashbackPct;
  final String cashbackDestinationLabel;
  final String selectedMethodId;
  final DateTime expiresAt;

  int get totalWalletUsedPence =>
      walletFundedUsedPence + walletCashbackUsedPence;
  bool get isWalletOnly => externalShortfallPence == 0;
  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

/// Canonical payment states (V3.3 §06).
enum HnfPaymentState {
  created('Created'),
  requiresAction('Requires action'),
  pending('Pending'),
  confirmed('Confirmed'),
  failed('Failed'),
  cancelled('Cancelled'),
  refunded('Refunded'),
  disputed('Disputed');

  const HnfPaymentState(this.label);
  final String label;
}

/// Separate supplier issuance states (V3.3 §06).
enum HnfSupplierState {
  notStarted('Awaiting payment'),
  pending('Pending issuance'),
  issued('Issued'),
  failed('Issuance failed'),
  unknown('Status unknown — verifying'),
  cancelled('Cancelled');

  const HnfSupplierState(this.label);
  final String label;
}

@immutable
class HnfOrder {
  const HnfOrder({
    required this.orderId,
    required this.orderRef,
    required this.idempotencyKey,
    required this.brandId,
    required this.brandName,
    required this.isLocal,
    required this.faceValuePence,
    required this.walletFundedUsedPence,
    required this.walletCashbackUsedPence,
    required this.externalPaidPence,
    required this.cashbackPence,
    required this.paymentMethodLabel,
    required this.paymentState,
    required this.supplierState,
    required this.createdAt,
    this.issuedCardId,
  });

  final String orderId;
  final String orderRef;
  final String idempotencyKey;
  final String brandId;
  final String brandName;
  final bool isLocal;
  final int faceValuePence;
  final int walletFundedUsedPence;
  final int walletCashbackUsedPence;
  final int externalPaidPence;
  final int cashbackPence;
  final String paymentMethodLabel;
  final HnfPaymentState paymentState;
  final HnfSupplierState supplierState;
  final DateTime createdAt;
  final String? issuedCardId;

  int get totalWalletUsedPence =>
      walletFundedUsedPence + walletCashbackUsedPence;

  HnfOrder copyWith({
    HnfPaymentState? paymentState,
    HnfSupplierState? supplierState,
    String? issuedCardId,
  }) {
    return HnfOrder(
      orderId: orderId,
      orderRef: orderRef,
      idempotencyKey: idempotencyKey,
      brandId: brandId,
      brandName: brandName,
      isLocal: isLocal,
      faceValuePence: faceValuePence,
      walletFundedUsedPence: walletFundedUsedPence,
      walletCashbackUsedPence: walletCashbackUsedPence,
      externalPaidPence: externalPaidPence,
      cashbackPence: cashbackPence,
      paymentMethodLabel: paymentMethodLabel,
      paymentState: paymentState ?? this.paymentState,
      supplierState: supplierState ?? this.supplierState,
      createdAt: createdAt,
      issuedCardId: issuedCardId ?? this.issuedCardId,
    );
  }
}
