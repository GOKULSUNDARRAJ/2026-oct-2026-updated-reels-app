import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:hnf_shop_and_save/hnf_shop_and_save.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../api_config.dart';
import 'deep_link_service.dart';

/// Connects HNF Shop & Save's `Secure checkout` screen to RedCherry's backend
/// Stripe Checkout gateway (`/api/monetization/stripe/create-giftcard-session`
/// and `/api/monetization/stripe/verify-giftcard-session`).
///
/// Secret keys (`sk_test_...` / `sk_live_...`) stay exclusively on the backend
/// (`Admin Panel -> Payment Gateway`), never inside the mobile binary.
class GiftCardStripeService extends HnfExternalCheckoutGateway {
  GiftCardStripeService._();
  static final GiftCardStripeService instance = GiftCardStripeService._();

  @override
  String get providerName => 'Stripe';

  @override
  Stream<HnfExternalPaymentReturnEvent> get returnStream =>
      DeepLinkService.instance.stripeReturnStream
          .where((e) => e.isGiftCard)
          .map(
            (e) => HnfExternalPaymentReturnEvent(
              status: e.status,
              sessionId: e.sessionId,
              orderId: e.orderId,
            ),
          );

  @override
  HnfExternalPaymentReturnEvent? consumePendingReturnEvent() {
    final ev = DeepLinkService.instance.consumePendingGiftCardEvent();
    if (ev == null) return null;
    return HnfExternalPaymentReturnEvent(
      status: ev.status,
      sessionId: ev.sessionId,
      orderId: ev.orderId,
    );
  }

  @override
  Future<HnfExternalCheckoutSession> startExternalCheckout({
    required HnfOrder order,
    required HnfCheckoutQuote quote,
    required String customerEmail,
    required String customerName,
    required String externalCustomerId,
  }) async {
    final res = await http
        .post(
          Uri.parse(
            '${ApiConfig.baseUrl}/monetization/stripe/create-giftcard-session',
          ),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'orderId': order.orderId,
            'orderRef': order.orderRef,
            'brandId': order.brandId,
            'brandName': order.brandName,
            'amountPence': quote.externalShortfallPence,
            'faceValuePence': quote.faceValuePence,
            'walletUsedPence': quote.totalWalletUsedPence,
            'paymentMethodId': quote.selectedMethodId,
            'currency': 'GBP',
            'customerEmail': customerEmail,
            'customerName': customerName,
            'userId': externalCustomerId,
          }),
        )
        .timeout(const Duration(seconds: 15));

    Map<String, dynamic> body = {};
    try {
      body = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {}

    if (res.statusCode != 200 || body['checkoutUrl'] == null) {
      final errMsg =
          (body['error'] ?? 'Could not start Stripe Checkout. Please retry.')
              .toString();
      throw StateError(errMsg);
    }

    final checkoutUrl = body['checkoutUrl'].toString().trim();
    final sessionId = (body['sessionId'] ?? '').toString().trim();
    final environment = (body['environment'] ?? 'test').toString().trim();

    final opened = await reopenCheckoutUrl(checkoutUrl);
    if (!opened) {
      throw StateError('Unable to open Stripe Checkout browser.');
    }

    return HnfExternalCheckoutSession(
      sessionId: sessionId,
      checkoutUrl: checkoutUrl,
      amountPence: quote.externalShortfallPence,
      currency: (body['currency'] ?? 'GBP').toString(),
      environment: environment,
      providerLabel: 'Stripe',
    );
  }

  @override
  Future<bool> reopenCheckoutUrl(String checkoutUrl) async {
    final uri = Uri.tryParse(checkoutUrl.trim());
    if (uri == null) return false;
    try {
      // Chrome Custom Tabs (Android) / SFSafariViewController (iOS) unlocks Google Pay & Apple Pay
      final inApp = await launchUrl(
        uri,
        mode: LaunchMode.inAppBrowserView,
      );
      if (inApp) return true;
    } catch (e) {
      debugPrint('[GiftCardStripeService] inAppBrowserView failed: $e');
    }
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('[GiftCardStripeService] externalApplication failed: $e');
      return false;
    }
  }

  @override
  Future<HnfExternalPaymentVerification> verifyExternalCheckout(
    String sessionId,
  ) async {
    final cleanId = sessionId.trim();
    if (cleanId.isEmpty) {
      return const HnfExternalPaymentVerification(
        verified: false,
        status: 'invalid',
        paymentStatus: 'unpaid',
        errorMessage: 'Missing Stripe session ID.',
      );
    }
    try {
      final res = await http
          .post(
            Uri.parse(
              '${ApiConfig.baseUrl}/monetization/stripe/verify-giftcard-session',
            ),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'sessionId': cleanId}),
          )
          .timeout(const Duration(seconds: 12));

      Map<String, dynamic> data = {};
      try {
        data = jsonDecode(res.body) as Map<String, dynamic>;
      } catch (_) {}

      if (res.statusCode != 200) {
        return HnfExternalPaymentVerification(
          verified: false,
          status: 'error',
          paymentStatus: 'unpaid',
          errorMessage:
              (data['error'] ?? 'Could not verify Stripe payment.').toString(),
        );
      }

      return HnfExternalPaymentVerification(
        verified: data['verified'] == true,
        status: (data['status'] ?? 'open').toString(),
        paymentStatus: (data['paymentStatus'] ?? 'unpaid').toString(),
        paymentIntentId: data['paymentIntentId']?.toString(),
      );
    } catch (e) {
      return HnfExternalPaymentVerification(
        verified: false,
        status: 'network_error',
        paymentStatus: 'unpaid',
        errorMessage: 'Unable to verify Stripe payment right now ($e).',
      );
    }
  }
}
