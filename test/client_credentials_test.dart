import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:fn_invoice_verifier/api/fn_reader_api_client.dart';
import 'package:fn_invoice_verifier/auth/client_credentials_token_provider.dart';
import 'package:fn_invoice_verifier/config/api_config.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fixtures.dart';

http.Response _tokenAnswer(String token, {int expiresIn = 3600}) =>
    http.Response(
      jsonEncode({
        'access_token': token,
        'token_type': 'Bearer',
        'expires_in': expiresIn,
      }),
      200,
      headers: {'content-type': 'application/json'},
    );

ClientCredentialsTokenProvider _provider(
  MockClient client, {
  DateTime Function()? now,
  String id = 'client-id',
  String secret = 'client-secret',
}) =>
    ClientCredentialsTokenProvider(
      baseUrl: Uri.parse('https://fnreaderapi.com/'),
      clientId: id,
      clientSecret: secret,
      timeout: const Duration(seconds: 30),
      httpClient: client,
      now: now,
    );

ApiConfig _config({
  AuthMode authMode = AuthMode.clientCredentials,
  String id = 'client-id',
  String secret = 'client-secret',
  bool release = false,
}) =>
    ApiConfig(
      baseUrl: Uri.parse('https://fnreaderapi.com'),
      authMode: authMode,
      devAccessToken: '',
      requestTimeout: const Duration(seconds: 75),
      clientId: id,
      clientSecret: secret,
      isReleaseBuild: release,
    );

void main() {
  group('token request', () {
    test('POST /oauth/token, form-encoded, with HTTP Basic credentials',
        () async {
      late http.Request seen;
      final tokens = _provider(MockClient((request) async {
        seen = request;
        return _tokenAnswer('tok-1');
      }));

      expect(await tokens.accessToken(), 'tok-1');
      expect(seen.method, 'POST');
      expect(seen.url.toString(), 'https://fnreaderapi.com/oauth/token');
      expect(seen.headers['Content-Type'],
          startsWith('application/x-www-form-urlencoded'));
      expect(seen.body, 'grant_type=client_credentials');
      expect(
        seen.headers['Authorization'],
        'Basic ${base64.encode(utf8.encode('client-id:client-secret'))}',
      );
    });

    test('form-encodes the ID and secret before Base64 (RFC 6749 2.3.1)',
        () async {
      late http.Request seen;
      final tokens = _provider(
        MockClient((request) async {
          seen = request;
          return _tokenAnswer('tok');
        }),
        secret: 'a:b c+d',
      );

      await tokens.accessToken();
      final basic = seen.headers['Authorization']!.substring('Basic '.length);
      expect(utf8.decode(base64.decode(basic)), 'client-id:a%3Ab+c%2Bd');
    });
  });

  group('token reuse', () {
    test('reuses a token until shortly before it expires', () async {
      var calls = 0;
      var now = DateTime(2026, 12, 17, 10);
      final tokens = _provider(
        MockClient((_) async => _tokenAnswer('tok-${++calls}')),
        now: () => now,
      );

      expect(await tokens.accessToken(), 'tok-1');
      now = now.add(const Duration(minutes: 58));
      expect(await tokens.accessToken(), 'tok-1');
      now = now.add(const Duration(minutes: 1, seconds: 1));
      expect(await tokens.accessToken(), 'tok-2');
      expect(calls, 2);
    });

    test('requests at the same time share one token request', () async {
      var calls = 0;
      final answer = Completer<http.Response>();
      final tokens = _provider(MockClient((_) {
        calls++;
        return answer.future;
      }));

      final first = tokens.accessToken();
      final second = tokens.accessToken();
      answer.complete(_tokenAnswer('tok'));

      expect(await first, 'tok');
      expect(await second, 'tok');
      expect(calls, 1);
    });

    test('after a 401 the API request is sent again with a new token',
        () async {
      var tokenCalls = 0;
      final bearers = <String?>[];
      final client = MockClient((request) async {
        if (request.url.path == '/oauth/token') {
          return _tokenAnswer('tok-${++tokenCalls}');
        }
        bearers.add(request.headers['Authorization']);
        return bearers.length == 1
            ? http.Response(
                jsonEncode(errorDocument('401', 'unauthorized')), 401)
            : http.Response(jsonEncode(emptyDocument), 200);
      });
      final api = FnReaderApiClient(
        config: _config(),
        tokens: _provider(client),
        httpClient: client,
      );

      final response = await api.scanInvoice(fakeQr);

      expect(response.statusCode, 200);
      expect(bearers, ['Bearer tok-1', 'Bearer tok-2']);
    });
  });

  group('failures', () {
    test('a refused credential gives no token (the API then answers 401)',
        () async {
      final tokens = _provider(MockClient((_) async =>
          http.Response(jsonEncode({'error': 'invalid_client'}), 401)));

      expect(await tokens.accessToken(), isNull);
    });

    test('an answer without access_token gives no token', () async {
      final tokens =
          _provider(MockClient((_) async => http.Response('{}', 200)));

      expect(await tokens.accessToken(), isNull);
    });

    test('no connection is a network failure, like for the API', () async {
      final tokens = _provider(
          MockClient((_) async => throw http.ClientException('offline')));

      await expectLater(
        tokens.accessToken(),
        throwsA(isA<ApiTransportException>()
            .having((e) => e.kind, 'kind', TransportFailure.network)),
      );
    });
  });

  group('configuration', () {
    test('parses FN_API_AUTH=client-credentials', () {
      expect(AuthMode.parse('client-credentials'), AuthMode.clientCredentials);
    });

    test('allowed in debug and profile builds', () {
      final config = _config();
      expect(config.allowsClientCredentials, isTrue);
      expect(config.problems, isEmpty);
    });

    test('refused in release builds', () {
      final config = _config(release: true);
      expect(config.allowsClientCredentials, isFalse);
      expect(config.problems.join(), contains('refused in release builds'));
    });

    test('reports a missing ID or secret', () {
      expect(_config(secret: '').problems.join(),
          contains('FN_API_CLIENT_SECRET is empty'));
    });
  });
}
