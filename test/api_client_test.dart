import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:fn_invoice_verifier/api/fn_reader_api_client.dart';
import 'package:fn_invoice_verifier/auth/token_provider.dart';
import 'package:fn_invoice_verifier/config/api_config.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fixtures.dart';

ApiConfig _config({
  String base = 'https://fnreaderapi.com',
  Duration timeout = const Duration(seconds: 75),
}) =>
    ApiConfig(
      baseUrl: Uri.parse(base),
      authMode: AuthMode.devToken,
      devAccessToken: 'tok',
      requestTimeout: timeout,
    );

class _RefreshingTokens implements TokenProvider {
  int refreshes = 0;
  String token = 'old';

  @override
  Future<String?> accessToken() async => token;

  @override
  Future<bool> refreshAfterUnauthorized() async {
    refreshes++;
    token = 'new';
    return true;
  }
}

void main() {
  group('request', () {
    test('GET /api/invoices with the QR text unchanged in filter[qr]', () async {
      late http.Request seen;
      final api = FnReaderApiClient(
        config: _config(),
        tokens: const StaticTokenProvider('tok'),
        httpClient: MockClient((request) async {
          seen = request;
          return http.Response(jsonEncode(emptyDocument), 200);
        }),
      );

      await api.scanInvoice(fakeQr);

      expect(seen.method, 'GET');
      expect(seen.url.host, 'fnreaderapi.com');
      expect(seen.url.path, '/api/invoices');
      expect(seen.url.queryParameters, {'filter[qr]': fakeQr});
      expect(seen.headers['Accept'], 'application/vnd.api+json');
      expect(seen.headers['Authorization'], 'Bearer tok');
    });

    test('characters with meaning in URLs survive the round trip', () {
      const tricky = 'RDCF01;a b&c=d+e#f/g?h%20;é';
      final api = FnReaderApiClient(
        config: _config(),
        tokens: const NoAuthTokenProvider(),
        httpClient: MockClient((_) async => http.Response('', 500)),
      );
      final uri = api.scanInvoiceUri(tricky);
      expect(uri.queryParameters, {'filter[qr]': tricky});
      expect(uri.query, 'filter%5Bqr%5D=${Uri.encodeComponent(tricky)}');
    });

    test('a base URL with a path (proxy) keeps it', () {
      final api = FnReaderApiClient(
        config: _config(base: 'https://proxy.example/fn/'),
        tokens: const NoAuthTokenProvider(),
      );
      expect(api.scanInvoiceUri('x').path, '/fn/api/invoices');
    });

    test('no Authorization header without a token', () async {
      late http.Request seen;
      final api = FnReaderApiClient(
        config: _config(),
        tokens: const NoAuthTokenProvider(),
        httpClient: MockClient((request) async {
          seen = request;
          return http.Response(jsonEncode(emptyDocument), 200);
        }),
      );
      await api.scanInvoice(fakeQr);
      expect(seen.headers.containsKey('Authorization'), isFalse);
    });
  });

  group('401', () {
    test('a static token is not retried', () async {
      var calls = 0;
      final api = FnReaderApiClient(
        config: _config(),
        tokens: const StaticTokenProvider('tok'),
        httpClient: MockClient((_) async {
          calls++;
          return http.Response('', 401);
        }),
      );
      final response = await api.scanInvoice(fakeQr);
      expect(response.statusCode, 401);
      expect(calls, 1);
    });

    test('a refreshable token is refreshed and the request sent once more',
        () async {
      final tokens = _RefreshingTokens();
      final seenTokens = <String?>[];
      final api = FnReaderApiClient(
        config: _config(),
        tokens: tokens,
        httpClient: MockClient((request) async {
          seenTokens.add(request.headers['Authorization']);
          return http.Response('', 401);
        }),
      );
      await api.scanInvoice(fakeQr);
      expect(seenTokens, ['Bearer old', 'Bearer new']);
      expect(tokens.refreshes, 1);
    });
  });

  group('transport', () {
    test('no answer within the timeout is a timeout', () async {
      final api = FnReaderApiClient(
        config: _config(timeout: const Duration(milliseconds: 20)),
        tokens: const NoAuthTokenProvider(),
        httpClient: MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          return http.Response('', 200);
        }),
      );
      await expectLater(
        api.scanInvoice(fakeQr),
        throwsA(isA<ApiTransportException>()
            .having((e) => e.kind, 'kind', TransportFailure.timeout)),
      );
    });

    test('a client exception is a network failure', () async {
      final api = FnReaderApiClient(
        config: _config(),
        tokens: const NoAuthTokenProvider(),
        httpClient: MockClient((_) async => throw http.ClientException('x')),
      );
      await expectLater(
        api.scanInvoice(fakeQr),
        throwsA(isA<ApiTransportException>()
            .having((e) => e.kind, 'kind', TransportFailure.network)),
      );
    });

    test('Retry-After is read from the response', () async {
      final api = FnReaderApiClient(
        config: _config(),
        tokens: const NoAuthTokenProvider(),
        httpClient: MockClient((_) async => http.Response(
              jsonEncode(errorDocument('429', 'too-many-requests')),
              429,
              headers: {'retry-after': '12'},
            )),
      );
      final response = await api.scanInvoice(fakeQr);
      expect(response.retryAfter, const Duration(seconds: 12));
    });

    test('the default timeout is never under the documented 70 s', () {
      expect(
        ApiConfig.fromEnvironment().requestTimeout,
        greaterThanOrEqualTo(ApiConfig.minimumTimeout),
      );
    });
  });

  group('parseRetryAfter', () {
    final now = DateTime.utc(2026, 12, 8, 12);

    test('seconds', () {
      expect(FnReaderApiClient.parseRetryAfter('30', now),
          const Duration(seconds: 30));
      expect(FnReaderApiClient.parseRetryAfter(' 5 ', now),
          const Duration(seconds: 5));
    });

    test('HTTP date', () {
      expect(
        FnReaderApiClient.parseRetryAfter('Tue, 08 Dec 2026 12:01:00 GMT', now),
        const Duration(minutes: 1),
      );
    });

    test('missing or unreadable', () {
      expect(FnReaderApiClient.parseRetryAfter(null, now), isNull);
      expect(FnReaderApiClient.parseRetryAfter('soon', now), isNull);
    });
  });
}
