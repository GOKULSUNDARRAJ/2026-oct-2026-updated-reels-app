import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum OnboardingSpotlightShape {
  circle,
  roundedRect,
}

/// Reusable definition for any spotlight step in the interactive tutorial.
/// Additional features can be highlighted later simply by defining a new step.
class OnboardingTutorialStep {
  final String id;
  final GlobalKey targetKey;
  final OnboardingSpotlightShape shape;
  final double padding;
  final double borderRadius;
  final String messagePrefix;
  final String messageHighlight;
  final String messageSuffix;
  final String primaryActionLabel;
  final int stepNumber;
  final int totalSteps;

  const OnboardingTutorialStep({
    required this.id,
    required this.targetKey,
    required this.shape,
    this.padding = 8.0,
    this.borderRadius = 14.0,
    required this.messagePrefix,
    required this.messageHighlight,
    this.messageSuffix = '',
    required this.primaryActionLabel,
    required this.stepNumber,
    required this.totalSteps,
  });
}

/// Manages game-style onboarding tutorial state & SharedPreferences persistence.
///
/// Stored keys:
/// - `onboarding_tutorial_completed`
/// - `onboarding_wallet_step_completed`
/// - `onboarding_following_step_completed`
class TutorialManager extends ChangeNotifier {
  static const String kTutorialCompletedKey = 'onboarding_tutorial_completed';
  static const String kWalletStepCompletedKey = 'onboarding_wallet_step_completed';
  static const String kFollowingStepCompletedKey = 'onboarding_following_step_completed';

  static const String stepWallet = 'wallet';
  static const String stepFollowing = 'following';

  bool _isLoaded = false;
  bool _tutorialCompleted = false;
  bool _walletCompleted = false;
  bool _followingCompleted = false;
  bool _isVisible = false;
  String? _activeStepId;

  bool get isLoaded => _isLoaded;
  bool get isTutorialCompleted => _tutorialCompleted;
  bool get isWalletCompleted => _walletCompleted;
  bool get isFollowingCompleted => _followingCompleted;
  bool get isVisible => _isVisible && !_tutorialCompleted && _activeStepId != null;
  String? get activeStepId => _activeStepId;

  bool get isHighlightingWallet => isVisible && _activeStepId == stepWallet;
  bool get isHighlightingFollowing => isVisible && _activeStepId == stepFollowing;

  Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _tutorialCompleted = prefs.getBool(kTutorialCompletedKey) ?? false;
      _walletCompleted = prefs.getBool(kWalletStepCompletedKey) ?? false;
      _followingCompleted = prefs.getBool(kFollowingStepCompletedKey) ?? false;
      if (_walletCompleted && _followingCompleted) {
        _tutorialCompleted = true;
      }
      _isLoaded = true;
      notifyListeners();
    } catch (e) {
      debugPrint('[TutorialManager] initialize error: $e');
      _isLoaded = true;
      notifyListeners();
    }
  }

  /// Starts the tutorial automatically on first launch (never repeats once completed).
  void startIfNeeded() {
    if (!_isLoaded || _tutorialCompleted) return;
    if (!_walletCompleted) {
      _activeStepId = stepWallet;
      _isVisible = true;
      notifyListeners();
    } else if (!_followingCompleted) {
      _activeStepId = stepFollowing;
      _isVisible = true;
      notifyListeners();
    }
  }

  /// Temporarily pauses the overlay (e.g., while exploring Wallet or switching nav tabs)
  /// without marking the tutorial completed.
  void pauseOverlay() {
    if (_isVisible) {
      _isVisible = false;
      notifyListeners();
    }
  }

  /// Resumes the next pending tutorial step when returning to the Home feed.
  void resumeNextPendingStep() {
    if (!_isLoaded || _tutorialCompleted) return;
    if (!_walletCompleted) {
      _activeStepId = stepWallet;
      _isVisible = true;
      notifyListeners();
    } else if (!_followingCompleted) {
      _activeStepId = stepFollowing;
      _isVisible = true;
      notifyListeners();
    }
  }

  /// Marks the Wallet step completed.
  /// - When triggered via real Wallet tap: [advanceImmediately] = false so the user
  ///   can freely browse Wallet, and Step 2 (Following) triggers automatically as
  ///   soon as they flip back to the Home feed.
  /// - When triggered via the "Next" button: [advanceImmediately] = true to smoothly
  ///   transition directly to the Following step.
  Future<void> completeWalletStep({bool advanceImmediately = false}) async {
    _walletCompleted = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(kWalletStepCompletedKey, true);
    } catch (_) {}

    if (_followingCompleted) {
      await _markAllCompleted();
      return;
    }

    _activeStepId = stepFollowing;
    _isVisible = advanceImmediately;
    notifyListeners();
  }

  /// Marks the Following step & overall tutorial completed permanently.
  Future<void> completeFollowingStep() async {
    _followingCompleted = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(kFollowingStepCompletedKey, true);
    } catch (_) {}
    await _markAllCompleted();
  }

  /// Skips the remaining onboarding steps and persists completion so it never reappears.
  Future<void> skipTutorial() async {
    _walletCompleted = true;
    _followingCompleted = true;
    _tutorialCompleted = true;
    _isVisible = false;
    _activeStepId = null;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(kWalletStepCompletedKey, true);
      await prefs.setBool(kFollowingStepCompletedKey, true);
      await prefs.setBool(kTutorialCompletedKey, true);
    } catch (_) {}
  }

  Future<void> _markAllCompleted() async {
    _tutorialCompleted = true;
    _isVisible = false;
    _activeStepId = null;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(kTutorialCompletedKey, true);
    } catch (_) {}
  }

  /// Utility to reset persistence (useful for QA or a future "Replay Tutorial" option).
  Future<void> resetTutorial() async {
    _tutorialCompleted = false;
    _walletCompleted = false;
    _followingCompleted = false;
    _activeStepId = stepWallet;
    _isVisible = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(kTutorialCompletedKey);
      await prefs.remove(kWalletStepCompletedKey);
      await prefs.remove(kFollowingStepCompletedKey);
    } catch (_) {}
  }
}
