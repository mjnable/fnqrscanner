import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../config/api_config.dart';
import '../invoice_document/invoice_sharer.dart';
import '../invoice_document/receipt.dart';
import '../models/api_documents.dart';
import '../models/invoice.dart';
import '../state/verification_controller.dart';
import '../verification/verification_outcome.dart';
import 'formatting.dart';
import 'invoice_header_card.dart';
import 'invoice_screen.dart';
import 'share_invoice_button.dart';
import 'strings.dart';

/// Shows one [VerificationOutcome]: what it means, the invoice header when
/// verified, and the next actions.
class ResultView extends StatelessWidget {
  const ResultView({
    super.key,
    required this.outcome,
    required this.controller,
    required this.onScanAnother,
    required this.sharer,
    this.environment = ApiEnvironment.production,
    this.personalUsage = false,
    this.now,
  });

  final VerificationOutcome outcome;

  /// Signed-in builds show the person's own requests this month.
  final bool personalUsage;

  /// For tests: the moment monthly limits are counted from.
  final DateTime Function()? now;

  /// Shares a verified invoice as a PDF.
  final InvoiceSharer sharer;

  /// The account's setting, for answers that do not say which environment
  /// answered (refusals before any check).
  final ApiEnvironment environment;
  final VerificationController controller;
  final VoidCallback onScanAnother;

  @override
  Widget build(BuildContext context) {
    final outcome = this.outcome;
    final look = _ResultLook.of(
      outcome,
      Theme.of(context),
      S.nextMonthStart((now ?? DateTime.now)()),
    );
    // A result is labelled by the environment that answered it, never by the
    // setting alone: a test answer is always marked as one.
    final answered = switch (outcome) {
      InvoiceVerified(:final environment) => environment,
      InvoiceNotVerified(:final environment) => environment,
      _ => null,
    };
    final sandbox = (answered ?? environment) == ApiEnvironment.sandbox;
    final usage = switch (outcome) {
      InvoiceVerified(:final usage) => usage,
      InvoiceNotVerified(:final usage) => usage,
      _ => null,
    };

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (sandbox) ...[
          const SandboxNotice(),
          const SizedBox(height: 12),
        ],
        _ResultBanner(look: look),
        if (answered == ApiEnvironment.production && personalUsage)
          const _OfficialLine(),
        if ((sandbox || personalUsage) && usage != null)
          _UsageLine(usage: usage, personal: personalUsage),
        if (outcome is InvoiceNotVerified && outcome.registryMessage != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _LabelledText(
              label: S.registryMessage,
              text: outcome.registryMessage!,
            ),
          ),
        if (outcome is InvoiceVerified) ...[
          const SizedBox(height: 16),
          InvoiceHeaderCard(invoice: outcome.invoice),
          if (outcome.invoice.attributes.checkedAt case final checkedAt?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                S.checkedAt(Format.instant(checkedAt)),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          if (outcome.hasDetails) ...[
            const SizedBox(height: 16),
            _InvoiceActions(invoice: outcome.invoice, sharer: sharer),
          ],
        ],
        if (kDebugMode) _Diagnostics(outcome: outcome),
        const SizedBox(height: 24),
        if (controller.canRetry) ...[
          _RetryButton(controller: controller),
          const SizedBox(height: 12),
        ],
        FilledButton.tonalIcon(
          onPressed: onScanAnother,
          icon: const Icon(Icons.qr_code_scanner),
          label: const Text(S.scanAnother),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}

/// "View invoice" and "Share PDF", for an invoice with its details.
class _InvoiceActions extends StatelessWidget {
  const _InvoiceActions({required this.invoice, required this.sharer});

  final Invoice invoice;
  final InvoiceSharer sharer;

  @override
  Widget build(BuildContext context) {
    final receipt = InvoiceReceipt.of(invoice);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: () => unawaited(Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => InvoiceScreen(receipt: receipt, sharer: sharer),
            ),
          )),
          icon: const Icon(Icons.receipt_long),
          label: const Text(S.viewInvoice),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
        ),
        const SizedBox(height: 12),
        ShareInvoiceButton(receipt: receipt, sharer: sharer),
      ],
    );
  }
}

/// Colour, icon and words for each kind of outcome. The four kinds look
/// clearly different; only "verified" uses green, and nothing uses the red
/// of "forged".
class _ResultLook {
  const _ResultLook(this.icon, this.color, this.onColor, this.title, this.body);

  final IconData icon;
  final Color color;
  final Color onColor;
  final String title;
  final String body;

  static _ResultLook of(
    VerificationOutcome outcome,
    ThemeData theme,
    String nextMonth,
  ) {
    final dark = theme.brightness == Brightness.dark;
    final green = dark ? const Color(0xFF2E7D32) : const Color(0xFF1B5E20);
    final amber = dark ? const Color(0xFFB26A00) : const Color(0xFF8A4B00);
    final blue = dark ? const Color(0xFF1565C0) : const Color(0xFF0D47A1);
    final grey = dark ? const Color(0xFF546E7A) : const Color(0xFF455A64);

    return switch (outcome) {
      InvoiceVerified(:final hasDetails) => _ResultLook(
          Icons.verified,
          green,
          Colors.white,
          S.verifiedTitle,
          hasDetails ? S.verifiedBody : S.foundBody,
        ),
      InvoiceNotVerified(reason: NotVerifiedReason.notInRegistry) =>
        _ResultLook(
          Icons.search_off,
          amber,
          Colors.white,
          S.notVerifiedTitle,
          S.notInRegistryBody,
        ),
      InvoiceNotVerified(reason: NotVerifiedReason.notAnInvoiceCode) =>
        _ResultLook(
          Icons.qr_code_2,
          amber,
          Colors.white,
          S.notAnInvoiceCodeTitle,
          S.notAnInvoiceCodeBody,
        ),
      VerificationUnavailable(:final environmentUnavailable) => _ResultLook(
          Icons.cloud_off,
          blue,
          Colors.white,
          S.unavailableTitle,
          environmentUnavailable
              ? S.environmentUnavailableBody
              : S.unavailableBody,
        ),
      VerificationFailed(:final problem) => switch (problem) {
          TechnicalProblem.noConnection => _ResultLook(Icons.wifi_off, grey,
              Colors.white, S.noConnectionTitle, S.noConnectionBody),
          TechnicalProblem.timeout => _ResultLook(Icons.timer_off, grey,
              Colors.white, S.timeoutTitle, S.timeoutBody),
          TechnicalProblem.rateLimited => _ResultLook(Icons.hourglass_top, grey,
              Colors.white, S.rateLimitedTitle, S.rateLimitedBody),
          TechnicalProblem.server => _ResultLook(Icons.error_outline, grey,
              Colors.white, S.serverTitle, S.serverBody),
          TechnicalProblem.authentication => _ResultLook(Icons.lock_outline,
              grey, Colors.white, S.authenticationTitle, S.authenticationBody),
          TechnicalProblem.quotaExceeded => _ResultLook(Icons.event_busy, grey,
              Colors.white, S.quotaExceededTitle, S.quotaExceededBody),
          TechnicalProblem.userLimitReached => _ResultLook(Icons.event_busy,
              grey, Colors.white, S.userLimitTitle, S.userLimitBody(nextMonth)),
          TechnicalProblem.serviceFull => _ResultLook(
              Icons.event_busy,
              grey,
              Colors.white,
              S.serviceFullTitle,
              S.serviceFullBody(nextMonth)),
          TechnicalProblem.environmentMismatch => _ResultLook(
              Icons.sync_problem,
              grey,
              Colors.white,
              S.environmentMismatchTitle,
              S.environmentMismatchBody),
          TechnicalProblem.unexpected => _ResultLook(Icons.error_outline, grey,
              Colors.white, S.unexpectedTitle, S.unexpectedBody),
        },
    };
  }
}

class _ResultBanner extends StatelessWidget {
  const _ResultBanner({required this.look});

  final _ResultLook look;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: Card(
        color: look.color,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Icon(look.icon, size: 72, color: look.onColor),
              const SizedBox(height: 16),
              Text(
                look.title,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                    color: look.onColor, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              Text(
                look.body,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(color: look.onColor),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Says, in words, that results are tests: shown on every screen while test
/// checks are chosen, and on every test result.
class SandboxNotice extends StatelessWidget {
  const SandboxNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(Icons.science_outlined, color: scheme.onTertiaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                S.sandboxNotice,
                style: TextStyle(color: scheme.onTertiaryContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Says, in words, that a result is an official check.
class _OfficialLine extends StatelessWidget {
  const _OfficialLine();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.verified_outlined,
              size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Flexible(
            child: Text(S.officialCheck, style: theme.textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}

class _UsageLine extends StatelessWidget {
  const _UsageLine({required this.usage, this.personal = false});

  final ApiUsage usage;
  final bool personal;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(
        personal
            ? S.myUsage(usage.used, usage.included, usage.remaining)
            : S.sandboxUsage(usage.used, usage.included, usage.remaining),
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    );
  }
}

class _LabelledText extends StatelessWidget {
  const _LabelledText({required this.label, required this.text});

  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: theme.textTheme.labelLarge),
            const SizedBox(height: 4),
            Text(text),
          ],
        ),
      ),
    );
  }
}

/// Status and error codes, for developers. Shown in debug builds only.
class _Diagnostics extends StatelessWidget {
  const _Diagnostics({required this.outcome});

  final VerificationOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final text = switch (outcome) {
      VerificationUnavailable(:final diagnostic) => diagnostic,
      VerificationFailed(:final diagnostic) => diagnostic,
      _ => null,
    };
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: ExpansionTile(
        title: const Text(S.diagnostics),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: SelectableText(
              text,
              style: const TextStyle(fontFamily: 'monospace'),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Try again", disabled with a countdown while the API's Retry-After runs.
class _RetryButton extends StatefulWidget {
  const _RetryButton({required this.controller});

  final VerificationController controller;

  @override
  State<_RetryButton> createState() => _RetryButtonState();
}

class _RetryButtonState extends State<_RetryButton> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    if (widget.controller.retryWait > Duration.zero) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (widget.controller.retryWait == Duration.zero) _ticker?.cancel();
        setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wait = widget.controller.retryWait;
    final waiting = wait > Duration.zero;
    // Round up so the button never says "0 s" while still disabled.
    final seconds = (wait.inMilliseconds / 1000).ceil();
    return FilledButton.icon(
      onPressed: waiting ? null : () => unawaited(widget.controller.retry()),
      icon: const Icon(Icons.refresh),
      label: Text(waiting ? S.retryIn(seconds) : S.retry),
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
    );
  }
}
