import 'package:flutter_test/flutter_test.dart';
import 'package:fn_qr_scanner/api/fn_reader_api_client.dart';
import 'package:fn_qr_scanner/config/api_config.dart';
import 'package:fn_qr_scanner/verification/verification_outcome.dart';
import 'package:fn_qr_scanner/verification/verification_service.dart';

import 'fixtures.dart';

/// [verifiedDocument] or an empty answer, with [meta] as the API sends it.
Map<String, Object?> _answer(Map<String, Object?>? meta, {bool found = true}) =>
    {
      ...verifiedDocument,
      if (!found) 'data': const <Object?>[],
      if (meta != null) 'meta': meta,
    };

VerificationOutcome _interpret(
  int status,
  Object? json, {
  Duration? retryAfter,
}) =>
    VerificationService.interpret(
      ApiResponse(statusCode: status, json: json, retryAfter: retryAfter),
    );

const _sandboxUsage = {
  'environment': 'sandbox',
  'period': {'start': '2026-12-01', 'end': '2026-12-31'},
  'included': 500,
  'used': 120,
  'remaining': 380,
};

void main() {
  group('the environment that answered', () {
    test('a sandbox answer is shown with its usage', () {
      final outcome = _interpret(
        200,
        _answer({'environment': 'sandbox', 'usage': _sandboxUsage})
      );
      expect(outcome, isA<InvoiceVerified>());
      final usage = (outcome as InvoiceVerified).usage!;
      expect(usage.used, 120);
      expect(usage.included, 500);
      expect(usage.remaining, 380);
      expect(usage.periodEnd, '2026-12-31');
    });

    test('every result carries the environment that answered', () {
      for (final found in [true, false]) {
        final sandbox = _interpret(
          200,
          _answer({'environment': 'sandbox', 'usage': _sandboxUsage},
              found: found),
        );
        final production =
            _interpret(200, _answer({'environment': 'production'}, found: found));
        expect(_environmentOf(sandbox), ApiEnvironment.sandbox,
            reason: 'found: $found');
        expect(_environmentOf(production), ApiEnvironment.production,
            reason: 'found: $found');
      }
    });

    test('an answer without an environment is production, as before', () {
      expect(_environmentOf(_interpret(200, verifiedDocument)),
          ApiEnvironment.production);
    });

    test('an environment that is not one is refused, never guessed', () {
      for (final value in <Object?>[
        'PRODUCTION',
        'Sandbox',
        'staging',
        '',
        null,
        42,
        ['production'],
      ]) {
        final outcome = _interpret(200, _answer({'environment': value}));
        expect(outcome, isA<VerificationFailed>(), reason: '$value');
        expect((outcome as VerificationFailed).problem,
            TechnicalProblem.environmentMismatch,
            reason: '$value');
        expect(outcome.isRetryable, isFalse);
      }
    });

    test('a refused QR code says which environment refused it', () {
      final outcome = _interpret(400, {
        'errors': [
          {'status': '400', 'code': 'invalid-qr'},
        ],
        'meta': {'environment': 'sandbox'},
      });
      expect(_environmentOf(outcome), ApiEnvironment.sandbox);
    });

    test('the answering environment is read from meta, known names only', () {
      expect(
          VerificationService.answeredEnvironment({
            'meta': {'environment': 'sandbox'}
          }),
          ApiEnvironment.sandbox);
      expect(
          VerificationService.answeredEnvironment({
            'errors': const <Object?>[],
            'meta': {'environment': 'production'}
          }),
          ApiEnvironment.production);
      for (final json in <Object?>[
        null,
        'sandbox',
        <Object?>['sandbox'],
        {'environment': 'sandbox'},
        {'meta': 'sandbox'},
        {
          'meta': {'environment': 'live'}
        },
      ]) {
        expect(VerificationService.answeredEnvironment(json), isNull,
            reason: '$json');
      }
    });

    test('unreadable usage is left out, the answer still shown', () {
      for (final usage in <Object?>[
        'lots',
        {'used': -1},
        {'used': '5'},
        {'used': 5, 'included': 'all'},
      ]) {
        final outcome = _interpret(
          200,
          _answer({'environment': 'sandbox', 'usage': usage})
        );
        expect(outcome, isA<InvoiceVerified>(), reason: '$usage');
        expect((outcome as InvoiceVerified).usage, isNull, reason: '$usage');
      }
    });
  });

  group('the environments\' errors', () {
    test('429 quota-exceeded: the month is used up, no retry', () {
      final outcome = _interpret(
        429,
        {
          'errors': [
            {
              'status': '429',
              'code': 'quota-exceeded',
              'title': 'Too Many Requests'
            },
          ],
        },
        retryAfter: const Duration(days: 3),
      );
      final failed = outcome as VerificationFailed;
      expect(failed.problem, TechnicalProblem.quotaExceeded);
      expect(failed.isRetryable, isFalse);
    });

    test('429 without a code is still the rate limit', () {
      final failed =
          _interpret(429, null) as VerificationFailed;
      expect(failed.problem, TechnicalProblem.rateLimited);
      expect(failed.isRetryable, isTrue);
    });

    test('503 environment-unavailable: unavailable, never a verdict', () {
      final outcome = _interpret(
        503,
        {
          'errors': [
            {'status': '503', 'code': 'environment-unavailable'},
          ],
        },
        retryAfter: const Duration(minutes: 5),
      );
      final unavailable = outcome as VerificationUnavailable;
      expect(unavailable.environmentUnavailable, isTrue);
      expect(unavailable.isRetryable, isTrue);
      expect(unavailable.retryAfter, const Duration(minutes: 5));

      final registry = _interpret(
          503,
          {
            'errors': [
              {'status': '503', 'code': 'registry-unavailable'},
            ],
          })
          as VerificationUnavailable;
      expect(registry.environmentUnavailable, isFalse);
    });
  });

  group('the old build setting', () {
    test('only "sandbox" and "production" name an environment', () {
      expect(ApiEnvironment.parse('sandbox'), ApiEnvironment.sandbox);
      expect(ApiEnvironment.parse(' production '), ApiEnvironment.production);
      for (final value in ['Sandbox', 'live', 'test', '', null]) {
        expect(ApiEnvironment.parse(value), isNull, reason: '$value');
      }
    });

    test('FN_API_ENVIRONMENT is reported as no longer used', () {
      final config = ApiConfig(
        baseUrl: Uri.parse('https://fnreaderapi.com/scanner'),
        requestTimeout: ApiConfig.minimumTimeout,
        retiredSettings: const ['FN_API_ENVIRONMENT'],
      );
      expect(config.problems.join(), contains('FN_API_ENVIRONMENT is no longer used'));
    });
  });
}

ApiEnvironment? _environmentOf(VerificationOutcome outcome) => switch (outcome) {
      InvoiceVerified(:final environment) => environment,
      InvoiceNotVerified(:final environment) => environment,
      _ => null,
    };
