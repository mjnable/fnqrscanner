import '../models/api_documents.dart';
import '../models/invoice.dart';

/// What a verification attempt established. The UI shows one screen per kind.
sealed class VerificationOutcome {
  const VerificationOutcome();

  /// Whether sending the same QR code again could give a different answer.
  bool get isRetryable;

  /// When set, the API asked us to wait this long before retrying.
  Duration? get retryAfter => null;
}

/// The registry knows the invoice.
final class InvoiceVerified extends VerificationOutcome {
  const InvoiceVerified(this.invoice, {this.usage});

  final Invoice invoice;

  /// The month's checks in this environment, when the API gave them.
  final ApiUsage? usage;

  /// False when the registry confirmed the invoice but returned no details
  /// (`status: found`).
  bool get hasDetails => invoice.attributes.status == InvoiceStatus.verified;

  @override
  bool get isRetryable => false;
}

enum NotVerifiedReason {
  /// The registry answered and does not know this invoice.
  notInRegistry,

  /// The scanned QR code is not a DRC normalised invoice code (`invalid-qr`).
  notAnInvoiceCode,
}

/// The invoice could not be verified. Not a verdict of forgery.
final class InvoiceNotVerified extends VerificationOutcome {
  const InvoiceNotVerified(this.reason, {this.registryMessage, this.usage});

  final NotVerifiedReason reason;

  /// The month's checks in this environment, when the API gave them.
  final ApiUsage? usage;

  /// SYGDEF's own message, when it gave one.
  final String? registryMessage;

  @override
  bool get isRetryable => false;
}

/// The registry (SYGDEF) could not be reached, or the environment of the
/// app's credential cannot check invoices now: nothing is known about the
/// invoice, so it must never be shown as invalid.
final class VerificationUnavailable extends VerificationOutcome {
  const VerificationUnavailable({
    this.retryAfter,
    required this.diagnostic,
    this.environmentUnavailable = false,
  });

  /// True for `environment-unavailable`: the whole environment cannot check
  /// invoices for now, rather than SYGDEF not answering this one check.
  final bool environmentUnavailable;

  @override
  final Duration? retryAfter;
  final String diagnostic;

  @override
  bool get isRetryable => true;
}

enum TechnicalProblem {
  noConnection,
  timeout,
  rateLimited,
  server,
  authentication,

  /// The sandbox's checks for the month are used up (`quota-exceeded`).
  quotaExceeded,

  /// The person's own monthly limit is reached (FN QR Scanner backend,
  /// `quota-exceeded` with scope `user`).
  userLimitReached,

  /// The service's monthly capacity is used up (FN QR Scanner backend,
  /// `quota-exceeded` with scope `service`).
  serviceFull,

  /// The answer came from another environment than the build's: never shown
  /// as a result (a sandbox answer is not an official verification).
  environmentMismatch,
  unexpected,
}

/// The check did not complete for a technical reason.
final class VerificationFailed extends VerificationOutcome {
  const VerificationFailed(
    this.problem, {
    this.retryAfter,
    required this.diagnostic,
  });

  final TechnicalProblem problem;

  @override
  final Duration? retryAfter;

  /// For developers only: status, error codes. Never the QR text.
  final String diagnostic;

  /// A refused credential, a used-up month or the wrong environment will
  /// give the same answer again: retrying cannot help.
  @override
  bool get isRetryable => switch (problem) {
        TechnicalProblem.authentication ||
        TechnicalProblem.quotaExceeded ||
        TechnicalProblem.userLimitReached ||
        TechnicalProblem.serviceFull ||
        TechnicalProblem.environmentMismatch =>
          false,
        _ => true,
      };
}
