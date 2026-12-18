import 'package:flutter_test/flutter_test.dart';
import 'package:fn_qr_scanner/api/fn_reader_api_client.dart';
import 'package:fn_qr_scanner/models/invoice.dart';
import 'package:fn_qr_scanner/verification/verification_outcome.dart';
import 'package:fn_qr_scanner/verification/verification_service.dart';

import 'fixtures.dart';

VerificationOutcome _interpret(
  int status,
  Object? json, {
  Duration? retryAfter,
}) =>
    VerificationService.interpret(
      ApiResponse(statusCode: status, json: json, retryAfter: retryAfter),
    );

void main() {
  test('200 with an invoice: verified, with its details', () {
    final outcome = _interpret(200, verifiedDocument);
    expect(outcome, isA<InvoiceVerified>());
    final verified = outcome as InvoiceVerified;
    expect(verified.hasDetails, isTrue);
    final a = verified.invoice.attributes;
    expect(verified.invoice.id, 'FAKE-CODE-0000-1111-2222-3333');
    expect(a.number, '2200000021/2026');
    expect(a.seller?.address, ['1 Avenue Fake', 'Kinshasa']);
    expect(a.client?.extra, {'Extra label': 'extra value'});
    expect(a.items?.single.amount, '2000.00');
    expect(a.totals?.totalInclTax, '2320.00');
    expect(a.totals?.totalInclTaxUsd, isNull);
    expect(a.security?.counters, '44/70 FV');
  });

  test('200 with status found: verified, without details', () {
    final outcome = _interpret(200, {
      'jsonapi': {'version': '1.1'},
      'data': [
        {
          'type': 'invoices',
          'id': 'X',
          'attributes': {'status': 'found'},
        },
      ],
    });
    expect(outcome, isA<InvoiceVerified>());
    expect((outcome as InvoiceVerified).hasDetails, isFalse);
    expect(outcome.invoice.attributes.status, InvoiceStatus.found);
  });

  test('200 with an unknown status is never shown as verified', () {
    final outcome = _interpret(200, {
      'jsonapi': {'version': '1.1'},
      'data': [
        {
          'type': 'invoices',
          'id': 'X',
          'attributes': {'status': 'something-new'},
        },
      ],
    });
    expect(outcome, isA<VerificationFailed>());
    expect(
        (outcome as VerificationFailed).problem, TechnicalProblem.unexpected);
  });

  test('200 with empty data: not verified, with the registry message', () {
    final outcome = _interpret(200, emptyDocument);
    expect(outcome, isA<InvoiceNotVerified>());
    final notVerified = outcome as InvoiceNotVerified;
    expect(notVerified.reason, NotVerifiedReason.notInRegistry);
    expect(notVerified.registryMessage, 'Facture introuvable');
    expect(notVerified.isRetryable, isFalse);
  });

  test('200 that is not a JSON:API document: unexpected', () {
    expect(
      (_interpret(200, null) as VerificationFailed).problem,
      TechnicalProblem.unexpected,
    );
    expect(
      (_interpret(200, {'data': 'nope'}) as VerificationFailed).problem,
      TechnicalProblem.unexpected,
    );
  });

  test('400 invalid-qr: not an invoice QR code', () {
    final outcome = _interpret(400, errorDocument('400', 'invalid-qr'));
    expect(outcome, isA<InvoiceNotVerified>());
    expect(
      (outcome as InvoiceNotVerified).reason,
      NotVerifiedReason.notAnInvoiceCode,
    );
  });

  test('other 400 codes: unexpected (a contract problem), not a verdict', () {
    final outcome = _interpret(400, errorDocument('400', 'invalid-parameter'));
    expect(
        (outcome as VerificationFailed).problem, TechnicalProblem.unexpected);
  });

  test('401: authentication, not retryable', () {
    final outcome = _interpret(401, errorDocument('401', 'unauthenticated'));
    expect((outcome as VerificationFailed).problem,
        TechnicalProblem.authentication);
    expect(outcome.isRetryable, isFalse);
  });

  test('429: rate limited, carries Retry-After', () {
    final outcome = _interpret(
      429,
      errorDocument('429', 'too-many-requests'),
      retryAfter: const Duration(seconds: 30),
    );
    expect(
        (outcome as VerificationFailed).problem, TechnicalProblem.rateLimited);
    expect(outcome.retryAfter, const Duration(seconds: 30));
    expect(outcome.isRetryable, isTrue);
  });

  test('503 registry-unavailable: unavailable, never invalid', () {
    final outcome = _interpret(
      503,
      errorDocument('503', 'registry-unavailable'),
      retryAfter: const Duration(seconds: 60),
    );
    expect(outcome, isA<VerificationUnavailable>());
    expect(outcome.retryAfter, const Duration(seconds: 60));
    expect(outcome.isRetryable, isTrue);
  });

  test('503 without a body: unavailable', () {
    expect(_interpret(503, null), isA<VerificationUnavailable>());
  });

  test('500 and 502: server error, retryable', () {
    for (final status in [500, 502]) {
      final outcome = _interpret(status, null);
      expect((outcome as VerificationFailed).problem, TechnicalProblem.server);
      expect(outcome.isRetryable, isTrue);
    }
  });

  test('diagnostics hold status and codes, never the QR text', () {
    final outcome =
        _interpret(503, errorDocument('503', 'registry-unavailable'))
            as VerificationUnavailable;
    expect(outcome.diagnostic, contains('503'));
    expect(outcome.diagnostic, contains('registry-unavailable'));
    expect(outcome.diagnostic, isNot(contains('RDCF01')));
  });
}
