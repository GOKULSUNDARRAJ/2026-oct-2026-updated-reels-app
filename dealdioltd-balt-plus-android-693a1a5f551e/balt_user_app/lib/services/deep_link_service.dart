import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

class StripeReturnEvent {
  final String status; // 'success' | 'cancel'
  final String sessionId;
  final DateTime receivedAt;

  StripeReturnEvent({
    required this.status,
    required this.sessionId,
    DateTime? receivedAt,
  }) : receivedAt = receivedAt ?? DateTime.now();

  bool get isSuccess => status.toLowerCase() == 'success';
}

/// Listens for `baltreels://stripe-return?status=...&session_id=...` deep links
/// coming back from Chrome Custom Tabs (Android) or SFSafariViewController (iOS),
/// dismisses the in-app browser sheet, and notifies active listeners immediately.
class DeepLinkService {
  DeepLinkService._();
  static final DeepLinkService instance = DeepLinkService._();

  static const String appScheme = 'baltreels';

  final AppLinks _appLinks = AppLinks();
  final StreamController<StripeReturnEvent> _stripeReturnController =
      StreamController<StripeReturnEvent>.broadcast();

  StreamSubscription<Uri>? _linkSub;
  bool _initialized = false;
  StripeReturnEvent? _lastUnhandledStripeEvent;

  Stream<StripeReturnEvent> get stripeReturnStream =>
      _stripeReturnController.stream;

  StripeReturnEvent? consumePendingStripeEvent() {
    final ev = _lastUnhandledStripeEvent;
    _lastUnhandledStripeEvent = null;
    return ev;
  }

  Future<void> init() async {
    if (_initialized || kIsWeb) return;
    _initialized = true;

    try {
      final Uri? initialUri = await _appLinks.getInitialLink();
      if (initialUri != null) {
        await _handleIncomingUri(initialUri);
      }
    } catch (e) {
      debugPrint('[DeepLinkService] getInitialLink error: $e');
    }

    _linkSub = _appLinks.uriLinkStream.listen(
      (Uri uri) {
        _handleIncomingUri(uri);
      },
      onError: (Object err) {
        debugPrint('[DeepLinkService] uriLinkStream error: $err');
      },
    );
  }

  Future<void> _handleIncomingUri(Uri uri) async {
    debugPrint('[DeepLinkService] Incoming URI: $uri');
    if (uri.scheme.toLowerCase() == appScheme &&
        uri.host.toLowerCase() == 'stripe-return') {
      // Close SFSafariViewController / Chrome Custom Tab cleanly
      try {
        await closeInAppWebView();
      } catch (_) {}

      final status = (uri.queryParameters['status'] ?? 'success').trim();
      final sessionId = (uri.queryParameters['session_id'] ?? '').trim();
      final event = StripeReturnEvent(status: status, sessionId: sessionId);
      _lastUnhandledStripeEvent = event;
      _stripeReturnController.add(event);
    }
  }

  void dispose() {
    _linkSub?.cancel();
    _linkSub = null;
    _initialized = false;
  }
}
