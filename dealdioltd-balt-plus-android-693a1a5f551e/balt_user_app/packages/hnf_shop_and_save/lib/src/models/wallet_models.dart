import 'package:flutter/foundation.dart';

/// Strictly separated HNF wallet buckets (V3.3 §07 + Wallet Packages UC01–UC05).
/// All figures are integer minor units (GBP pence).
@immutable
class HnfWalletSummary {
  const HnfWalletSummary({
    required this.availableCashbackPence,
    required this.pendingCashbackPence,
    required this.customerFundedPence,
    required this.reservedPence,
    required this.restrictedGiftCardPence,
    this.subscriptionSavingsPence = 0,
    this.councilTaxSavingsPence = 0,
    this.retailerRewardsPence = 0,
    this.verifiedBankMask = '•••• 4821',
    this.verifiedBankName = 'Barclays UK (Demo)',
    this.isBankVerified = true,
  });

  final int availableCashbackPence;
  final int pendingCashbackPence;
  final int customerFundedPence;
  final int reservedPence;
  final int restrictedGiftCardPence;
  final int subscriptionSavingsPence;
  final int councilTaxSavingsPence;
  final int retailerRewardsPence;
  final String verifiedBankMask;
  final String verifiedBankName;
  final bool isBankVerified;

  /// Spendable balance for eligible voucher purchases ONLY.
  /// Strictly excludes pending cashback, reserved funds, restricted gift cards,
  /// subscription savings, council tax savings, retailer rewards, and charity donations.
  int get totalSpendablePence => availableCashbackPence + customerFundedPence;

  HnfWalletSummary copyWith({
    int? availableCashbackPence,
    int? pendingCashbackPence,
    int? customerFundedPence,
    int? reservedPence,
    int? restrictedGiftCardPence,
    int? subscriptionSavingsPence,
    int? councilTaxSavingsPence,
    int? retailerRewardsPence,
    bool? isBankVerified,
  }) {
    return HnfWalletSummary(
      availableCashbackPence:
          availableCashbackPence ?? this.availableCashbackPence,
      pendingCashbackPence: pendingCashbackPence ?? this.pendingCashbackPence,
      customerFundedPence: customerFundedPence ?? this.customerFundedPence,
      reservedPence: reservedPence ?? this.reservedPence,
      restrictedGiftCardPence:
          restrictedGiftCardPence ?? this.restrictedGiftCardPence,
      subscriptionSavingsPence:
          subscriptionSavingsPence ?? this.subscriptionSavingsPence,
      councilTaxSavingsPence:
          councilTaxSavingsPence ?? this.councilTaxSavingsPence,
      retailerRewardsPence: retailerRewardsPence ?? this.retailerRewardsPence,
      verifiedBankMask: verifiedBankMask,
      verifiedBankName: verifiedBankName,
      isBankVerified: isBankVerified ?? this.isBankVerified,
    );
  }
}

enum HnfCashbackDestination {
  normal('normal', 'Normal Wallet'),
  subscription('subscription', 'TV Subscription Savings'),
  council('council', 'Council Tax Savings'),
  charity('charity', 'Charity Giving'),
  retailer('retailer', 'Retailer Rewards Wallet');

  const HnfCashbackDestination(this.apiValue, this.label);
  final String apiValue;
  final String label;

  static HnfCashbackDestination fromApi(String? raw) {
    return switch (raw) {
      'subscription' => HnfCashbackDestination.subscription,
      'council' => HnfCashbackDestination.council,
      'charity' => HnfCashbackDestination.charity,
      'retailer' => HnfCashbackDestination.retailer,
      _ => HnfCashbackDestination.normal,
    };
  }
}

enum HnfLedgerBucket {
  availableCashback('Available cashback'),
  pendingCashback('Pending cashback'),
  customerFunded('Customer-funded'),
  reserved('Reserved'),
  restrictedGiftCard('Restricted gift card'),
  subscriptionSavings('TV subscription savings'),
  councilTaxSavings('Council tax savings'),
  retailerRewards('Retailer rewards');

  const HnfLedgerBucket(this.label);
  final String label;
}

@immutable
class HnfLedgerEntry {
  const HnfLedgerEntry({
    required this.id,
    required this.journalRef,
    required this.title,
    required this.subtitle,
    required this.amountPence,
    required this.bucket,
    required this.status,
    required this.createdAt,
    this.orderRef,
  });

  final String id;
  final String journalRef;
  final String title;
  final String subtitle;

  /// Positive for credit, negative for debit (integer minor units).
  final int amountPence;
  final HnfLedgerBucket bucket;
  final String status;
  final DateTime createdAt;
  final String? orderRef;

  bool get isCredit => amountPence >= 0;
}

@immutable
class HnfGraphPoint {
  const HnfGraphPoint({
    required this.date,
    required this.savingsPence,
    required this.remainingPence,
    required this.label,
  });

  final String date;
  final int savingsPence;
  final int remainingPence;
  final String label;

  factory HnfGraphPoint.fromJson(Map<String, dynamic> j) => HnfGraphPoint(
        date: (j['date'] ?? '').toString(),
        savingsPence: (j['savings_pence'] as num?)?.toInt() ?? 0,
        remainingPence: (j['remaining_pence'] as num?)?.toInt() ?? 0,
        label: (j['label'] ?? '').toString(),
      );
}

@immutable
class HnfSubscriptionEventItem {
  const HnfSubscriptionEventItem({
    required this.id,
    required this.eventType,
    required this.monthsAdded,
    required this.amountPence,
    required this.reference,
    required this.status,
    required this.createdAt,
    this.newExpiryDate,
  });

  final String id;
  final String eventType;
  final int monthsAdded;
  final int amountPence;
  final String reference;
  final String status;
  final String createdAt;
  final String? newExpiryDate;

  factory HnfSubscriptionEventItem.fromJson(Map<String, dynamic> j) =>
      HnfSubscriptionEventItem(
        id: (j['id'] ?? '').toString(),
        eventType: (j['event_type'] ?? '').toString(),
        monthsAdded: (j['months_added'] as num?)?.toInt() ?? 0,
        amountPence: (j['amount_pence'] as num?)?.toInt() ?? 0,
        reference: (j['reference'] ?? '').toString(),
        status: (j['status'] ?? 'confirmed').toString(),
        createdAt: (j['created_at'] ?? '').toString(),
        newExpiryDate: j['new_expiry_date'] as String?,
      );
}

@immutable
class HnfSubscriptionOverview {
  const HnfSubscriptionOverview({
    this.linked = false,
    this.subscriberId,
    this.boxId,
    this.mobileNumber,
    this.planName = 'Annual Plan (12 months)',
    this.currentExpiryDate,
    this.annualPricePence = 10000,
    this.extraMonthPricePence = 1000,
    this.savingsPence = 0,
    this.remainingAnnualCostPence = 10000,
    this.annualRenewedThisCycle = false,
    this.projectedExtraMonths = 0,
    this.confirmedExtraMonths = 0,
    this.canApplyAnnualRenewal = false,
    this.canApplyExtraMonths = false,
    this.pendingCashbackPence = 0,
    this.graph = const [],
    this.events = const [],
  });

  final bool linked;
  final String? subscriberId;
  final String? boxId;
  final String? mobileNumber;
  final String planName;
  final String? currentExpiryDate;
  final int annualPricePence;
  final int extraMonthPricePence;
  final int savingsPence;
  final int remainingAnnualCostPence;
  final bool annualRenewedThisCycle;
  final int projectedExtraMonths;
  final int confirmedExtraMonths;
  final bool canApplyAnnualRenewal;
  final bool canApplyExtraMonths;
  final int pendingCashbackPence;
  final List<HnfGraphPoint> graph;
  final List<HnfSubscriptionEventItem> events;

  double get progressRatio => annualPricePence <= 0
      ? 0.0
      : (annualRenewedThisCycle
          ? 1.0
          : (savingsPence / annualPricePence).clamp(0.0, 1.0));
}

@immutable
class HnfCouncilRecordItem {
  const HnfCouncilRecordItem({
    required this.id,
    required this.recordKind,
    required this.amountPence,
    required this.paymentDate,
    required this.status,
    this.reference,
  });

  final String id;
  final String recordKind;
  final int amountPence;
  final String paymentDate;
  final String status;
  final String? reference;

  bool get isManualSelfReport => recordKind == 'manual_self_report';

  factory HnfCouncilRecordItem.fromJson(Map<String, dynamic> j) =>
      HnfCouncilRecordItem(
        id: (j['id'] ?? '').toString(),
        recordKind: (j['record_kind'] ?? 'manual_self_report').toString(),
        amountPence: (j['amount_pence'] as num?)?.toInt() ?? 0,
        paymentDate: (j['payment_date'] ?? '').toString(),
        status: (j['status'] ?? 'recorded').toString(),
        reference: j['reference'] as String?,
      );
}

@immutable
class HnfCouncilOverview {
  const HnfCouncilOverview({
    this.configured = false,
    this.councilName = 'London Borough of Hillingdon',
    this.mode = 'manual',
    this.accountReference,
    this.monthlyTargetPence = 0,
    this.dueDayOfMonth = 1,
    this.savingsPence = 0,
    this.reservedForCyclePence = 0,
    this.confirmedAppliedPence = 0,
    this.selfReportedForCyclePence = 0,
    this.fundingGapPence = 0,
    this.targetSourceLabel = 'Self-entered target',
    this.billPaidVerified = false,
    this.pendingCashbackPence = 0,
    this.graph = const [],
    this.records = const [],
  });

  final bool configured;
  final String councilName;
  final String mode;
  final String? accountReference;
  final int monthlyTargetPence;
  final int dueDayOfMonth;
  final int savingsPence;
  final int reservedForCyclePence;
  final int confirmedAppliedPence;
  final int selfReportedForCyclePence;
  final int fundingGapPence;
  final String targetSourceLabel;
  final bool billPaidVerified;
  final int pendingCashbackPence;
  final List<HnfGraphPoint> graph;
  final List<HnfCouncilRecordItem> records;

  double get progressRatio => monthlyTargetPence <= 0
      ? 0.0
      : ((monthlyTargetPence - fundingGapPence) / monthlyTargetPence)
          .clamp(0.0, 1.0);
}

@immutable
class HnfCharityItem {
  const HnfCharityItem({
    required this.id,
    required this.name,
    required this.registrationNumber,
    required this.category,
    required this.summary,
    required this.status,
  });

  final String id;
  final String name;
  final String registrationNumber;
  final String category;
  final String summary;
  final String status;

  factory HnfCharityItem.fromJson(Map<String, dynamic> j) => HnfCharityItem(
        id: (j['id'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        registrationNumber: (j['registration_number'] ?? '').toString(),
        category: (j['category'] ?? 'Community').toString(),
        summary: (j['summary'] ?? '').toString(),
        status: (j['status'] ?? 'Active').toString(),
      );
}

@immutable
class HnfCharityDonationItem {
  const HnfCharityDonationItem({
    required this.id,
    required this.charityId,
    required this.charityName,
    required this.orderId,
    required this.brandName,
    required this.amountPence,
    required this.status,
    required this.createdAt,
    this.settlementRef,
  });

  final String id;
  final String charityId;
  final String charityName;
  final String orderId;
  final String brandName;
  final int amountPence;
  final String status;
  final String createdAt;
  final String? settlementRef;

  factory HnfCharityDonationItem.fromJson(Map<String, dynamic> j) =>
      HnfCharityDonationItem(
        id: (j['id'] ?? '').toString(),
        charityId: (j['charity_id'] ?? '').toString(),
        charityName: (j['charity_name'] ?? 'Charity').toString(),
        orderId: (j['order_id'] ?? '').toString(),
        brandName: (j['brand_name'] ?? '').toString(),
        amountPence: (j['amount_pence'] as num?)?.toInt() ?? 0,
        status: (j['status'] ?? 'awaiting_payout').toString(),
        createdAt: (j['created_at'] ?? '').toString(),
        settlementRef: j['settlement_ref'] as String?,
      );
}

@immutable
class HnfCharityOverview {
  const HnfCharityOverview({
    this.optedIn = false,
    this.selectedCharity,
    this.activeDirectoryCount = 0,
    this.committedPence = 0,
    this.awaitingPayoutPence = 0,
    this.paidPence = 0,
    this.pendingPence = 0,
    this.donations = const [],
  });

  final bool optedIn;
  final HnfCharityItem? selectedCharity;
  final int activeDirectoryCount;
  final int committedPence;
  final int awaitingPayoutPence;
  final int paidPence;
  final int pendingPence;
  final List<HnfCharityDonationItem> donations;
}

@immutable
class HnfRetailerRedemptionItem {
  const HnfRetailerRedemptionItem({
    required this.id,
    required this.merchantId,
    required this.merchantName,
    required this.billAmountPence,
    required this.redeemAmountPence,
    required this.otherTenderPence,
    required this.status,
    required this.createdAt,
    this.externalBillId,
    this.receiptRef,
  });

  final String id;
  final String merchantId;
  final String merchantName;
  final int billAmountPence;
  final int redeemAmountPence;
  final int otherTenderPence;
  final String status;
  final String createdAt;
  final String? externalBillId;
  final String? receiptRef;

  factory HnfRetailerRedemptionItem.fromJson(Map<String, dynamic> j) =>
      HnfRetailerRedemptionItem(
        id: (j['id'] ?? '').toString(),
        merchantId: (j['merchant_id'] ?? '').toString(),
        merchantName: (j['merchant_name'] ?? 'Honey & Ghee').toString(),
        billAmountPence: (j['bill_amount_pence'] as num?)?.toInt() ?? 0,
        redeemAmountPence: (j['redeem_amount_pence'] as num?)?.toInt() ?? 0,
        otherTenderPence: (j['other_tender_pence'] as num?)?.toInt() ?? 0,
        status: (j['status'] ?? 'awaiting_authorisation').toString(),
        createdAt: (j['created_at'] ?? '').toString(),
        externalBillId: j['external_bill_id'] as String?,
        receiptRef: j['receipt_ref'] as String?,
      );
}

@immutable
class HnfRetailerOverview {
  const HnfRetailerOverview({
    this.optedIn = false,
    this.merchantId,
    this.merchantName = 'Honey & Ghee',
    this.retailerRewardsPence = 0,
    this.pendingCashbackPence = 0,
    this.pendingRequests = const [],
    this.history = const [],
  });

  final bool optedIn;
  final String? merchantId;
  final String merchantName;
  final int retailerRewardsPence;
  final int pendingCashbackPence;
  final List<HnfRetailerRedemptionItem> pendingRequests;
  final List<HnfRetailerRedemptionItem> history;
}

@immutable
class HnfWalletOverview {
  const HnfWalletOverview({
    this.destination = HnfCashbackDestination.normal,
    this.destinationId,
    this.destinationLabel = 'Normal Wallet',
    this.consentVersion = 0,
    this.subscription = const HnfSubscriptionOverview(),
    this.council = const HnfCouncilOverview(),
    this.charity = const HnfCharityOverview(),
    this.retailer = const HnfRetailerOverview(),
  });

  final HnfCashbackDestination destination;
  final String? destinationId;
  final String destinationLabel;
  final int consentVersion;
  final HnfSubscriptionOverview subscription;
  final HnfCouncilOverview council;
  final HnfCharityOverview charity;
  final HnfRetailerOverview retailer;

  HnfWalletOverview copyWith({
    HnfCashbackDestination? destination,
    String? destinationId,
    String? destinationLabel,
    int? consentVersion,
    HnfSubscriptionOverview? subscription,
    HnfCouncilOverview? council,
    HnfCharityOverview? charity,
    HnfRetailerOverview? retailer,
  }) {
    return HnfWalletOverview(
      destination: destination ?? this.destination,
      destinationId: destinationId ?? this.destinationId,
      destinationLabel: destinationLabel ?? this.destinationLabel,
      consentVersion: consentVersion ?? this.consentVersion,
      subscription: subscription ?? this.subscription,
      council: council ?? this.council,
      charity: charity ?? this.charity,
      retailer: retailer ?? this.retailer,
    );
  }
}

/// Record of one host-app subscription month automatically or manually funded
/// by confirmed cashback (e.g. Red Cherry Deal Swipes Pass £2.00 / month).
@immutable
class HnfHostSubscriptionEvent {
  const HnfHostSubscriptionEvent({
    required this.id,
    required this.title,
    required this.monthsAdded,
    required this.amountPence,
    required this.createdAt,
    this.newExpiryDate,
  });

  final String id;
  final String title;
  final int monthsAdded;
  final int amountPence;
  final DateTime createdAt;
  final DateTime? newExpiryDate;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'monthsAdded': monthsAdded,
        'amountPence': amountPence,
        'createdAt': createdAt.toIso8601String(),
        'newExpiryDate': newExpiryDate?.toIso8601String(),
      };

  factory HnfHostSubscriptionEvent.fromJson(Map<String, dynamic> j) =>
      HnfHostSubscriptionEvent(
        id: (j['id'] ?? '').toString(),
        title: (j['title'] ?? 'Subscription extended').toString(),
        monthsAdded: (j['monthsAdded'] as num?)?.toInt() ?? 1,
        amountPence: (j['amountPence'] as num?)?.toInt() ?? 200,
        createdAt: DateTime.tryParse((j['createdAt'] ?? '').toString()) ??
            DateTime.now(),
        newExpiryDate: j['newExpiryDate'] != null
            ? DateTime.tryParse(j['newExpiryDate'].toString())
            : null,
      );
}

/// Live snapshot of the host app's built-in monthly subscription (e.g. Red Cherry
/// 100 free deal swipes + £2.00/month auto-subscribing Deal Swipes Pass).
@immutable
class HnfHostSubscriptionSnapshot {
  const HnfHostSubscriptionSnapshot({
    this.planName = 'Unlimited Deal Swipes Pass',
    this.freeSwipesUsed = 0,
    this.freeSwipeLimit = 100,
    this.isSubscribed = false,
    this.daysRemaining = 0,
    this.expiresAt,
    this.monthlyPricePence = 200,
    this.autoSubscribeEnabled = false,
    this.eligibleCashbackPence = 0,
    this.monthsFundedByCashback = 0,
    this.totalCashbackAppliedPence = 0,
    this.isProcessing = false,
    this.events = const [],
  });

  final String planName;
  final int freeSwipesUsed;
  final int freeSwipeLimit;
  final bool isSubscribed;
  final int daysRemaining;
  final DateTime? expiresAt;
  final int monthlyPricePence;
  final bool autoSubscribeEnabled;
  final int eligibleCashbackPence;
  final int monthsFundedByCashback;
  final int totalCashbackAppliedPence;
  final bool isProcessing;
  final List<HnfHostSubscriptionEvent> events;

  int get remainingFreeSwipes =>
      (freeSwipeLimit - freeSwipesUsed).clamp(0, freeSwipeLimit);
  bool get freeSwipesFinished => freeSwipesUsed >= freeSwipeLimit;
  int get penceTowardNextMonth =>
      eligibleCashbackPence.clamp(0, monthlyPricePence);
  int get remainingPenceForNextMonth =>
      (monthlyPricePence - eligibleCashbackPence).clamp(0, monthlyPricePence);
  double get nextMonthProgress => monthlyPricePence <= 0
      ? 0.0
      : (eligibleCashbackPence / monthlyPricePence).clamp(0.0, 1.0);
  int get redeemableWholeMonths => monthlyPricePence <= 0
      ? 0
      : eligibleCashbackPence ~/ monthlyPricePence;
}

/// Optional bridge provided by a host app (e.g. Red Cherry) so `My Wallet`
/// displays live subscription status and automatically converts every £2.00
/// collected cashback into +1 subscription month once free swipes finish.
abstract class HnfHostSubscriptionBridge {
  ValueListenable<HnfHostSubscriptionSnapshot> get statusListenable;

  /// Called by `HnfRewardsController` whenever live wallet balances update.
  Future<void> onWalletSynced(Object controller);

  /// Updates whether collected cashback automatically funds & stacks months.
  Future<void> setAutoSubscribeEnabled(bool enabled);

  /// Manually applies £2.00 of collected cashback to activate/extend +1 month.
  Future<({bool ok, String message})> redeemMonthNow();

  /// Optional host callback to open the native Deal Swipes Pass modal sheet.
  VoidCallback? get onOpenPassSheet;
}
