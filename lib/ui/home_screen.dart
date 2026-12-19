import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../config/api_config.dart';
import '../invoice_document/invoice_sharer.dart';
import '../state/verification_controller.dart';
import 'result_view.dart';
import 'scanner_screen.dart';
import 'strings.dart';

/// The app's single main screen: start, verifying, or a result.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.sharer,
    this.configProblems = const [],
    this.environment = ApiEnvironment.production,
    this.onOpenAccount,
  });

  final VerificationController controller;

  /// Signed-in builds: opens the account screen; also shows the person's
  /// own usage on results.
  final VoidCallback? onOpenAccount;

  /// Shares a verified invoice as a PDF.
  final InvoiceSharer sharer;
  final List<String> configProblems;

  /// The build's environment: a sandbox build is marked on every screen.
  final ApiEnvironment environment;

  Future<void> _scan(BuildContext context) async {
    if (controller.isBusy) return;
    controller.reset(); // Forget the previous result and its QR text.
    final qrText = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const ScannerScreen()),
    );
    if (qrText == null) return; // Scanner closed without a code.
    await controller.verify(qrText);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(S.appName),
        actions: [
          if (environment == ApiEnvironment.sandbox)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: Chip(
                avatar: Icon(Icons.science_outlined, size: 18),
                label: Text(S.sandboxBadge),
              ),
            ),
          if (onOpenAccount != null)
            IconButton(
              onPressed: onOpenAccount,
              icon: const Icon(Icons.account_circle_outlined),
              tooltip: S.account,
            ),
        ],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: switch (controller.state) {
              VerificationIdle() => _StartView(
                  key: const ValueKey('start'),
                  onScan: () => _scan(context),
                  configProblems: kDebugMode ? configProblems : const [],
                  sandbox: environment == ApiEnvironment.sandbox,
                ),
              VerificationInProgress() => _VerifyingView(
                  key: const ValueKey('verifying'),
                  onCancel: controller.cancel,
                ),
              VerificationCompleted(:final outcome) => ResultView(
                  key: ObjectKey(outcome),
                  outcome: outcome,
                  controller: controller,
                  onScanAnother: () => _scan(context),
                  sharer: sharer,
                  environment: environment,
                  personalUsage: onOpenAccount != null,
                ),
            },
          ),
        ),
      ),
    );
  }
}

class _StartView extends StatelessWidget {
  const _StartView({
    super.key,
    required this.onScan,
    required this.configProblems,
    this.sandbox = false,
  });

  final VoidCallback onScan;
  final List<String> configProblems;
  final bool sandbox;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        if (sandbox) const SandboxNotice(),
        const SizedBox(height: 32),
        Icon(Icons.verified_user, size: 96, color: theme.colorScheme.primary),
        const SizedBox(height: 24),
        Text(
          S.appName,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        Text(
          S.tagline,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 40),
        FilledButton.icon(
          onPressed: onScan,
          icon: const Icon(Icons.qr_code_scanner),
          label: const Text(S.scanInvoice),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(64),
            textStyle: theme.textTheme.titleLarge,
          ),
        ),
        if (configProblems.isNotEmpty) ...[
          const SizedBox(height: 32),
          Card(
            color: theme.colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(S.configProblems, style: theme.textTheme.titleSmall),
                  for (final problem in configProblems)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text('• $problem'),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _VerifyingView extends StatelessWidget {
  const _VerifyingView({super.key, required this.onCancel});

  /// Stops waiting for the registry and goes back to the start screen.
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 64,
              height: 64,
              child: CircularProgressIndicator(strokeWidth: 6),
            ),
            const SizedBox(height: 32),
            Text(
              S.verifying,
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              S.verifyingDetail,
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            OutlinedButton.icon(
              onPressed: onCancel,
              icon: const Icon(Icons.close),
              label: const Text(S.cancel),
              style: OutlinedButton.styleFrom(minimumSize: const Size(200, 52)),
            ),
          ],
        ),
      ),
    );
  }
}
