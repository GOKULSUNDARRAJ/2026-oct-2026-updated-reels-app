import 'package:flutter/foundation.dart';

enum HnfGiftCardStatus { active, partiallyUsed, used, expired }

@immutable
class HnfGiftCard {
  const HnfGiftCard({
    required this.id,
    required this.brandId,
    required this.brandName,
    required this.isLocal,
    required this.originalValuePence,
    required this.remainingBalancePence,
    required this.maskedCode,
    required this.demoCode,
    required this.demoPin,
    required this.purchasedAt,
    required this.expiryLabel,
    required this.redemptionInstructions,
    this.logoKey,
    this.orderRef,
    this.isExpired = false,
  });

  final String id;
  final String brandId;
  final String brandName;
  final bool isLocal;
  final int originalValuePence;
  final int remainingBalancePence;
  final String maskedCode;
  final String demoCode;
  final String demoPin;
  final DateTime purchasedAt;
  final String expiryLabel;
  final String redemptionInstructions;
  final String? logoKey;
  final String? orderRef;
  final bool isExpired;

  HnfGiftCardStatus get status {
    if (isExpired) return HnfGiftCardStatus.expired;
    if (remainingBalancePence <= 0) return HnfGiftCardStatus.used;
    if (remainingBalancePence < originalValuePence) {
      return HnfGiftCardStatus.partiallyUsed;
    }
    return HnfGiftCardStatus.active;
  }

  String get statusLabel {
    switch (status) {
      case HnfGiftCardStatus.active:
        return 'Active';
      case HnfGiftCardStatus.partiallyUsed:
        return 'Partially used';
      case HnfGiftCardStatus.used:
        return 'Used';
      case HnfGiftCardStatus.expired:
        return 'Expired';
    }
  }

  HnfGiftCard copyWith({int? remainingBalancePence}) {
    return HnfGiftCard(
      id: id,
      brandId: brandId,
      brandName: brandName,
      isLocal: isLocal,
      originalValuePence: originalValuePence,
      remainingBalancePence:
          remainingBalancePence ?? this.remainingBalancePence,
      maskedCode: maskedCode,
      demoCode: demoCode,
      demoPin: demoPin,
      purchasedAt: purchasedAt,
      expiryLabel: expiryLabel,
      redemptionInstructions: redemptionInstructions,
      logoKey: logoKey,
      orderRef: orderRef,
      isExpired: isExpired,
    );
  }
}

@immutable
class HnfRedemptionReceipt {
  const HnfRedemptionReceipt({
    required this.receiptRef,
    required this.merchantName,
    required this.branchName,
    required this.originalValuePence,
    required this.redeemedPence,
    required this.remainingPence,
    required this.completedAt,
    required this.tokenNonce,
  });

  final String receiptRef;
  final String merchantName;
  final String branchName;
  final int originalValuePence;
  final int redeemedPence;
  final int remainingPence;
  final DateTime completedAt;
  final String tokenNonce;
}

@immutable
class HnfNotificationItem {
  const HnfNotificationItem({
    required this.id,
    required this.title,
    required this.body,
    required this.timeAgo,
    this.isUnread = true,
  });

  final String id;
  final String title;
  final String body;
  final String timeAgo;
  final bool isUnread;

  HnfNotificationItem copyWith({bool? isUnread}) {
    return HnfNotificationItem(
      id: id,
      title: title,
      body: body,
      timeAgo: timeAgo,
      isUnread: isUnread ?? this.isUnread,
    );
  }
}

@immutable
class HnfSupportTicket {
  const HnfSupportTicket({
    required this.ticketRef,
    required this.type,
    required this.subject,
    required this.status,
    required this.createdAt,
    this.orderRef,
  });

  final String ticketRef;
  final String type;
  final String subject;
  final String status;
  final DateTime createdAt;
  final String? orderRef;
}
