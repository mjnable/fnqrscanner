import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:fn_qr_scanner/api/fn_reader_api_client.dart';
import 'package:fn_qr_scanner/auth/scanner_session.dart';
import 'package:fn_qr_scanner/auth/secret_store.dart';
import 'package:fn_qr_scanner/config/api_config.dart';
import 'package:fn_qr_scanner/verification/verification_outcome.dart';
import 'package:fn_qr_scanner/verification/verification_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fixtures.dart';

const _base = 'https://fnreaderapi.com/scanner';

/// The account's setting comes from the backend's session answers only. A
/// scan's `meta.environment` names the environment of the credential that
/// answered, which need not be the setting (on a local backend both
/// credentials can be sandbox ones): it labels the result, nothing more.
void main() {
  test('a scan answered by sandbox leaves the official setting alone',
      () async {
    final store = MemorySecretStore();
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/api/session')) {
        return http.Response(
            jsonEncode({
              'access_token': 'access-1',
              'token_type': 'Bearer',
              'expires_in': 900,
              'refresh_token': 'fqr_${'a' * 43}',
              'user': {
                'name': 'Ada',
                'environment': 'production',
                'sandbox_available': true
              },
            }),
            200);
      }
      return http.Response(
          jsonEncode({
            ...verifiedDocument,
            'meta': {'environment': 'sandbox'},
          }),
          200);
    });
    final session = ScannerSession(
      baseUrl: Uri.parse(_base),
      store: store,
      timeout: const Duration(seconds: 5),
      httpClient: client,
    );
    await session.exchange('C' * 43, device: 'Test phone');
    final verifier = VerificationService(FnReaderApiClient(
      config: ApiConfig(
        baseUrl: Uri.parse(_base),
        requestTimeout: ApiConfig.minimumTimeout,
      ),
      tokens: session,
      httpClient: client,
    ));

    final outcome = await verifier.verifyQr('QR');

    expect((outcome as InvoiceVerified).environment, ApiEnvironment.sandbox,
        reason: 'labelled by the answer');
    expect((session.state as SignedIn).environment, ApiEnvironment.production,
        reason: 'the setting is untouched');
    expect(store.values[ScannerSession.environmentKey], 'production');
  });
}
