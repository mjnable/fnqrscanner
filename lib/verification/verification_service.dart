import 'dart:developer' as developer;

import '../api/fn_reader_api_client.dart';
import '../config/api_config.dart';
import '../models/api_documents.dart';
import '../models/invoice.dart';
import 'verification_outcome.dart';

/// Verifies the invoice behind a scanned QR code.
abstract interface class InvoiceVerifier {
  Future<VerificationOutcome> verifyQr(String qrText);
}

/// Turns FN Reader API answers into [VerificationOutcome]s.
///
/// [environment] is the build's: an answer from another environment is never
/// shown as a result, so a sandbox (test) answer cannot pass for an official
/// one in a production build, nor the other way round.
class VerificationService implements InvoiceVerifier {
  VerificationService(this._api,
      {this.environment = ApiEnvironment.production});

  final FnReaderApiClient _api;
  final ApiEnvironment environment;

  @override
  Future<VerificationOutcome> verifyQr(String qrText) async {
    final ApiResponse response;
    try {
      response = await _api.scanInvoice(qrText);
    } on ApiTransportException catch (e) {
      _log('No answer: $e');
      return VerificationFailed(
        e.kind == TransportFailure.timeout
            ? TechnicalProblem.timeout
            : TechnicalProblem.noConnection,
        diagnostic: e.toString(),
      );
    }
    final outcome = interpret(response, environment: environment);
    _log('HTTP ${response.statusCode} -> ${outcome.runtimeType}');
    return outcome;
  }

  /// Maps one API answer to an outcome. Public for tests.
  static VerificationOutcome interpret(
    ApiResponse response, {
    ApiEnvironment environment = ApiEnvironment.production,
  }) {
    final status = response.statusCode;
    final errors = ApiError.listFrom(response.json);
    final codes = {
      for (final e in errors)
        if (e.code != null) e.code!
    };
    final diagnostic = _diagnostic(status, errors);

    if (status == 200) {
      return _interpretCollection(response.json, diagnostic, environment);
    }

    if (status == 400 && codes.contains('invalid-qr')) {
      return const InvoiceNotVerified(NotVerifiedReason.notAnInvoiceCode);
    }
    if (status == 401) {
      return VerificationFailed(
        TechnicalProblem.authentication,
        diagnostic: diagnostic,
      );
    }
    if (status == 429 && codes.contains('quota-exceeded')) {
      final scope = errors
          .where((e) => e.code == 'quota-exceeded')
          .map((e) => e.scope)
          .firstOrNull;
      return VerificationFailed(
        switch (scope) {
          'user' => TechnicalProblem.userLimitReached,
          'service' => TechnicalProblem.serviceFull,
          _ => TechnicalProblem.quotaExceeded,
        },
        retryAfter: response.retryAfter,
        diagnostic: diagnostic,
      );
    }
    if (status == 429) {
      return VerificationFailed(
        TechnicalProblem.rateLimited,
        retryAfter: response.retryAfter,
        diagnostic: diagnostic,
      );
    }
    // 503 is documented as registry-unavailable: SYGDEF could not be reached.
    if (status == 503 || codes.contains('registry-unavailable')) {
      return VerificationUnavailable(
        retryAfter: response.retryAfter,
        diagnostic: diagnostic,
        environmentUnavailable: codes.contains('environment-unavailable'),
      );
    }
    if (status >= 500 && status < 600) {
      return VerificationFailed(
        TechnicalProblem.server,
        retryAfter: response.retryAfter,
        diagnostic: diagnostic,
      );
    }
    // Any other answer (other 400 codes, 404, ...) means the app and the API
    // disagree on the contract: report it, never as a verdict on the invoice.
    return VerificationFailed(
      TechnicalProblem.unexpected,
      diagnostic: diagnostic,
    );
  }

  static VerificationOutcome _interpretCollection(
    Object? json,
    String diagnostic,
    ApiEnvironment environment,
  ) {
    final InvoiceCollectionDocument document;
    try {
      document = InvoiceCollectionDocument.fromJson(json);
    } on FormatException catch (e) {
      return VerificationFailed(
        TechnicalProblem.unexpected,
        diagnostic: '$diagnostic: ${e.message}',
      );
    }

    // Before environments the API sent none: that was production. Any other
    // answer must name the build's environment, or it is not shown.
    final answered = document.environment == null
        ? ApiEnvironment.production
        : ApiEnvironment.parse(document.environment);
    if (answered != environment) {
      return VerificationFailed(
        TechnicalProblem.environmentMismatch,
        diagnostic: '$diagnostic: answered by "${document.environment}", '
            'this build expects "${environment.name}" (FN_API_ENVIRONMENT)',
      );
    }

    if (document.data.isEmpty) {
      return InvoiceNotVerified(
        NotVerifiedReason.notInRegistry,
        registryMessage: document.metaMessage,
        usage: document.usage,
      );
    }

    final invoice = document.data.first;
    if (invoice.attributes.status == InvoiceStatus.unknown) {
      // Never claim "verified" on a status we do not understand.
      return VerificationFailed(
        TechnicalProblem.unexpected,
        diagnostic: '$diagnostic: unknown invoice status',
      );
    }
    return InvoiceVerified(invoice, usage: document.usage);
  }

  static String _diagnostic(int status, List<ApiError> errors) {
    final buffer = StringBuffer('HTTP $status');
    for (final e in errors) {
      buffer.write(' [${e.code ?? '-'}] ${e.title ?? ''}');
    }
    return buffer.toString();
  }

  // Logs outcomes only: the QR text (and the invoice it identifies) is never
  // logged.
  static void _log(String message) =>
      developer.log(message, name: 'fn_qr_scanner.verification');
}
