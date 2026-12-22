import 'package:flutter/material.dart';

import '../state/hnf_rewards_controller.dart';
import '../theme/hnf_rewards_theme.dart';
import '../widgets/app_brand_mark.dart';
import '../widgets/common_widgets.dart';

/// Screens 02 (Automatic account connection), 56 (Connection error),
/// and 57 (Offline & service unavailable).
class HnfAccountConnectionScreen extends StatelessWidget {
  const HnfAccountConnectionScreen({
    super.key,
    required this.controller,
    required this.onContinue,
    this.onRetry,
    this.onClose,
    this.showContinueButton = false,
  });

  final HnfRewardsController controller;
  final VoidCallback onContinue;
  final VoidCallback? onRetry;
  final VoidCallback? onClose;
  final bool showContinueButton;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    final status = controller.connectionStatus;

    return Scaffold(
      appBar: AppBar(
        leading: onClose != null
            ? IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: onClose,
              )
            : null,
        title: const Text('Shop & Save'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(),
              if (status == HnfConnectionStatus.offline)
                _buildErrorBody(
                  context,
                  icon: Icons.wifi_off_rounded,
                  title: 'You appear to be offline',
                  subtitle:
                      'Shop & Save requires an active connection to verify balances, issue vouchers, and redeem securely. Offline redemption is disabled.',
                  buttonLabel: 'Reconnect',
                  onPressed: () {
                    controller.setOfflineSimulated(false);
                    (onRetry ?? () => controller.initialize())();
                  },
                )
              else if (status == HnfConnectionStatus.error)
                _buildErrorBody(
                  context,
                  icon: Icons.cloud_off_rounded,
                  title: 'Connection unavailable',
                  subtitle:
                      '${controller.connectionError ?? 'Could not connect to your rewards account.'}\n\nNo duplicate payment or registration has been made.',
                  buttonLabel: 'Retry connection',
                  onPressed: onRetry ?? () => controller.initialize(),
                )
              else ...[
                HnfRewardBagMark(size: 64, color: c.primary),
                const SizedBox(height: 18),
                Text(
                  status == HnfConnectionStatus.connected
                      ? 'Welcome to Shop & Save'
                      : 'Connecting your rewards account',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: c.ink,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Signed in via ${controller.appKey.displayName} · no extra registration needed.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.inkMuted, fontSize: 13.5),
                ),
                const SizedBox(height: 24),
                HnfSurfaceCard(
                  child: Column(
                    children: [
                      _CheckRow(
                        label: 'Verify existing host account',
                        done: status == HnfConnectionStatus.connected,
                      ),
                      const Divider(height: 20),
                      _CheckRow(
                        label: 'Load customer profile (no passwords shared)',
                        done: status == HnfConnectionStatus.connected,
                      ),
                      const Divider(height: 20),
                      _CheckRow(
                        label: 'Load application theme & settings',
                        done: status == HnfConnectionStatus.connected,
                      ),
                      const Divider(height: 20),
                      _CheckRow(
                        label: 'Retrieve isolated rewards wallet',
                        done: status == HnfConnectionStatus.connected,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Account key: ${controller.appKey.apiKey} · ${controller.session.externalCustomerId}',
                  style: TextStyle(color: c.inkMuted, fontSize: 11.5),
                ),
              ],
              const Spacer(),
              if (status == HnfConnectionStatus.connected && showContinueButton)
                FilledButton(
                  onPressed: onContinue,
                  child: const Text('Explore rewards'),
                ),
              if (status == HnfConnectionStatus.connecting)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: c.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Authenticating…',
                        style: TextStyle(color: c.inkMuted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorBody(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required String buttonLabel,
    required VoidCallback onPressed,
  }) {
    final c = HnfRewardsColors.of(context);
    return Column(
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(color: c.dangerBg, shape: BoxShape.circle),
          child: Icon(icon, size: 34, color: c.dangerRed),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: c.ink,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: TextStyle(color: c.inkMuted, fontSize: 13.5, height: 1.45),
        ),
        const SizedBox(height: 24),
        FilledButton(onPressed: onPressed, child: Text(buttonLabel)),
      ],
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.label, required this.done});

  final String label;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: done ? c.cashbackMint : c.surfaceMuted,
            shape: BoxShape.circle,
          ),
          child: done
              ? Icon(Icons.check_rounded, size: 15, color: c.cashbackGreen)
              : Padding(
                  padding: const EdgeInsets.all(5),
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: c.primary,
                  ),
                ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: done ? c.ink : c.inkMuted,
              fontSize: 13.5,
              fontWeight: done ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
