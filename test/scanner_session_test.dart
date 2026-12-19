import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:flutter_test/flutter_test.dart';
import 'package:fn_qr_scanner/api/fn_reader_api_client.dart';
import 'package:fn_qr_scanner/auth/scanner_session.dart';
import 'package:fn_qr_scanner/auth/secret_store.dart';
import 'package:fn_qr_scanner/config/api_config.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _base = 'https://fnreaderapi.com/scanner';
final _code = 'C' * 43;
final _refresh1 = 'fqr_${'a' * 43}';
final _refresh2 = 'fqr_${'b' * 43}';

http.Response _json(int status, Object body) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

Map<String, Object?> _tokens(String access, String refresh,
        {String name = 'Ada Lovelace',
        int expiresIn = 900,
        Map<String, Object?> user = const {}}) =>
    {
      'access_token': access,
      'token_type': 'Bearer',
      'expires_in': expiresIn,
      'refresh_token': refresh,
      'user': {'name': name, ...user},
    };

/// Records requests and answers them with [handler].
class _Backend {
  _Backend(this.handler);

  final FutureOr<http.Response> Function(http.Request request) handler;
  final requests = <http.Request>[];

  late final client = MockClient((request) async {
    requests.add(request);
    return handler(request);
  });

  List<String> get paths =>
      [for (final r in requests) '${r.method} ${r.url.path}'];
}

ScannerSession _session(
  _Backend backend, {
  MemorySecretStore? store,
  String base = _base,
  bool allowHttp = false,
  DateTime Function()? now,
}) =>
    ScannerSession(
      baseUrl: Uri.parse(base),
      store: store ?? MemorySecretStore(),
      timeout: const Duration(seconds: 5),
      allowHttp: allowHttp,
      httpClient: backend.client,
      now: now,
    );

MemorySecretStore _storedSession({String base = _base, String? token}) =>
    MemorySecretStore({
      ScannerSession.refreshTokenKey: token ?? _refresh1,
      ScannerSession.baseKey: base,
      ScannerSession.nameKey: 'Ada Lovelace',
    });

void main() {
  group('signing in', () {
    test('a code is traded for tokens; the refresh token is stored', () async {
      final backend = _Backend((_) => _json(200, _tokens('access-1', _refresh1)));
      final store = MemorySecretStore();
      final session = _session(backend, store: store);

      expect(await session.exchange(_code, device: 'Android phone'),
          SignInResult.signedIn);

      final request = backend.requests.single;
      expect(request.method, 'POST');
      expect(request.url.toString(), '$_base/api/session');
      expect(jsonDecode(request.body),
          {'code': _code, 'device': 'Android phone'});
      expect(store.values, {
        ScannerSession.refreshTokenKey: _refresh1,
        ScannerSession.baseKey: _base,
        ScannerSession.nameKey: 'Ada Lovelace',
        ScannerSession.environmentKey: 'production',
        ScannerSession.sandboxAvailableKey: '0',
      });
      expect(session.state, isA<SignedIn>());
      expect((session.state as SignedIn).name, 'Ada Lovelace');
      // The access token is used from memory, never stored.
      expect(await session.accessToken(), 'access-1');
      expect(backend.requests, hasLength(1));
      expect(store.values.values, isNot(contains('access-1')));
    });

    test('malformed codes are never sent', () async {
      final backend = _Backend((_) => _json(200, _tokens('a', _refresh1)));
      final session = _session(backend);
      for (final code in [
        '',
        'short',
        'C' * 42,
        'C' * 44,
        '${'C' * 42}/',
        '${'C' * 42}=',
        '${'C' * 40}&x=',
      ]) {
        expect(await session.exchange(code, device: 'd'),
            SignInResult.codeRefused, reason: code);
      }
      expect(backend.requests, isEmpty);
      expect(session.state, isA<SignedOut>());
    });

    test('refused, disabled and unreachable', () async {
      final answers = <http.Response Function()>[
        () => _json(400, {'error': 'invalid_grant'}),
        () => _json(403, {'error': 'account_deactivated'}),
        () => _json(500, {}),
        () => throw const SocketException('down'),
        // A 200 without a usable refresh token is not a sign-in.
        () => _json(200, {'access_token': 'a', 'refresh_token': 'nope'}),
      ];
      var i = 0;
      final backend = _Backend((_) => answers[i++]());
      final store = MemorySecretStore();
      final session = _session(backend, store: store);

      expect(await session.exchange(_code, device: 'd'), SignInResult.codeRefused);
      expect(await session.exchange(_code, device: 'd'), SignInResult.deactivated);
      expect(await session.exchange(_code, device: 'd'), SignInResult.unavailable);
      expect(await session.exchange(_code, device: 'd'), SignInResult.unavailable);
      expect(await session.exchange(_code, device: 'd'), SignInResult.unavailable);
      expect(store.values, isEmpty);
      expect(session.state, isA<SignedOut>());
    });

    test('the name is shown without control characters, at most 100 long',
        () async {
      final backend = _Backend((_) => _json(
          200, _tokens('a', _refresh1, name: 'Ada\u0000\n\u001b[31m${'x' * 200}')));
      final session = _session(backend);
      await session.exchange(_code, device: 'd');
      final name = (session.state as SignedIn).name;
      expect(name, startsWith('Ada[31m'));
      expect(name.length, 100);
      expect(name, isNot(contains('\u0000')));
      expect(name, isNot(contains('\n')));
    });

    test('a plain-http backend is refused unless allowed (debug builds)',
        () async {
      final backend = _Backend((_) => _json(200, _tokens('a', _refresh1)));
      final refused = _session(backend, base: 'http://fnreaderapi.com/scanner');
      expect(await refused.exchange(_code, device: 'd'), SignInResult.codeRefused);
      expect(backend.requests, isEmpty);

      final local = _session(backend,
          base: 'http://127.0.0.1:8001/scanner', allowHttp: true);
      expect(await local.exchange(_code, device: 'd'), SignInResult.signedIn);
    });
  });

  group('the sign-in link', () {
    final session = _session(_Backend((_) => _json(500, {})));

    test('only this backend\'s link gives a code', () {
      expect(session.codeFrom(Uri.parse('$_base/app/signed-in?code=$_code')),
          _code);
      for (final link in [
        'https://evil.test/scanner/app/signed-in?code=$_code',
        'https://fnreaderapi.com.evil.test/scanner/app/signed-in?code=$_code',
        'http://fnreaderapi.com/scanner/app/signed-in?code=$_code',
        'https://fnreaderapi.com:8443/scanner/app/signed-in?code=$_code',
        'https://fnreaderapi.com/scanner/app/signed-in/../x?code=$_code',
        'https://fnreaderapi.com/scanner/app/signed-inx?code=$_code',
        'https://fnreaderapi.com/app/signed-in?code=$_code',
        'https://fnreaderapi.com/scanner/app/signed-in',
        'https://fnreaderapi.com/scanner/app/signed-in?code=short',
        'https://fnreaderapi.com/scanner/app/signed-in?code=${'C' * 42}%2F',
        'https://fnreaderapi.com/scanner/app/signed-in#code=$_code',
        'fnqrscanner://signed-in?code=$_code',
      ]) {
        expect(session.codeFrom(Uri.parse(link)), isNull, reason: link);
      }
    });

    test('the sign-in address', () {
      expect(session.signInUri().toString(), '$_base/auth/start');
      expect(session.signInUri(create: true, locale: 'fr').toString(),
          '$_base/auth/start?create=1&locale=fr');
      expect(session.signInUri(locale: '../x').toString(), '$_base/auth/start');
    });
  });

  group('the stored session', () {
    test('is restored, and its access token fetched when first needed',
        () async {
      final backend =
          _Backend((_) => _json(200, _tokens('access-2', _refresh2)));
      final store = _storedSession();
      final session = _session(backend, store: store);
      await session.restore();

      expect((session.state as SignedIn).name, 'Ada Lovelace');
      expect(backend.requests, isEmpty);
      expect(await session.accessToken(), 'access-2');
      expect(jsonDecode(backend.requests.single.body),
          {'refresh_token': _refresh1});
      expect(backend.requests.single.url.toString(),
          '$_base/api/session/refresh');
      // Rotated: the old token is gone.
      expect(store.values[ScannerSession.refreshTokenKey], _refresh2);
    });

    test('a token kept for another backend is never sent, and is dropped',
        () async {
      final backend = _Backend((_) => _json(200, _tokens('a', _refresh2)));
      final store = _storedSession(base: 'https://evil.test/scanner');
      final session = _session(backend, store: store);
      await session.restore();
      expect(session.state, isA<SignedOut>());
      expect(await session.accessToken(), isNull);
      expect(backend.requests, isEmpty);
      expect(store.values, isEmpty);
    });

    test('a malformed stored token is dropped', () async {
      final backend = _Backend((_) => _json(200, _tokens('a', _refresh2)));
      final store = _storedSession(token: 'fqr_short');
      final session = _session(backend, store: store);
      await session.restore();
      expect(session.state, isA<SignedOut>());
      expect(store.values, isEmpty);
    });

    test('unreadable storage is no session', () async {
      final session =
          ScannerSession(baseUrl: Uri.parse(_base), store: _Broken(), timeout: const Duration(seconds: 1));
      await session.restore();
      expect(session.state, isA<SignedOut>());
    });
  });

  group('refreshing', () {
    test('requests at the same moment share one refresh', () async {
      final answer = Completer<http.Response>();
      final backend = _Backend((_) => answer.future);
      final session = _session(backend, store: _storedSession());
      await session.restore();

      final tokens = [session.accessToken(), session.accessToken(), session.accessToken()];
      answer.complete(_json(200, _tokens('access-2', _refresh2)));
      expect(await Future.wait(tokens), ['access-2', 'access-2', 'access-2']);
      expect(backend.requests, hasLength(1));
    });

    test('an access token is renewed a minute before it expires', () async {
      var now = DateTime.utc(2026, 12, 19, 12);
      var n = 0;
      final backend = _Backend((_) {
        n++;
        return _json(200, _tokens('access-$n', 'fqr_${'$n' * 43}'));
      });
      final session = _session(backend, store: _storedSession(), now: () => now);
      await session.restore();
      expect(await session.accessToken(), 'access-1');
      now = now.add(const Duration(seconds: 839));
      expect(await session.accessToken(), 'access-1');
      now = now.add(const Duration(seconds: 1));
      expect(await session.accessToken(), 'access-2');
    });

    test('after a 401 the next request refreshes', () async {
      var n = 0;
      final backend = _Backend((_) {
        n++;
        return _json(200, _tokens('access-$n', 'fqr_${'$n' * 43}'));
      });
      final session = _session(backend, store: _storedSession());
      await session.restore();
      expect(await session.accessToken(), 'access-1');
      expect(await session.refreshAfterUnauthorized(), isTrue);
      expect(await session.accessToken(), 'access-2');
    });

    test('a refused refresh token signs out and forgets everything', () async {
      final backend = _Backend((_) => _json(400, {'error': 'invalid_grant'}));
      final store = _storedSession();
      final session = _session(backend, store: store);
      await session.restore();
      expect(await session.accessToken(), isNull);
      expect((session.state as SignedOut).reason, SignedOutReason.ended);
      expect(store.values, isEmpty);
      expect(await session.refreshAfterUnauthorized(), isFalse);
    });

    test('a disabled Zanabler account signs out, saying so', () async {
      final backend =
          _Backend((_) => _json(403, {'error': 'account_deactivated'}));
      final store = _storedSession();
      final session = _session(backend, store: store);
      await session.restore();
      expect(await session.accessToken(), isNull);
      expect((session.state as SignedOut).reason, SignedOutReason.deactivated);
      expect(store.values, isEmpty);
    });

    test('a server error or no network keeps the session', () async {
      final answers = <http.Response Function()>[
        () => _json(503, {}),
        () => throw const SocketException('down'),
        () => _json(200, _tokens('access-1', _refresh2)),
      ];
      var i = 0;
      final backend = _Backend((_) => answers[i++]());
      final store = _storedSession();
      final session = _session(backend, store: store);
      await session.restore();

      await expectLater(session.accessToken(), throwsA(isA<ApiTransportException>()));
      await expectLater(session.accessToken(), throwsA(isA<ApiTransportException>()));
      expect(session.state, isA<SignedIn>());
      expect(store.values[ScannerSession.refreshTokenKey], _refresh1);
      expect(await session.accessToken(), 'access-1');
    });
  });

  group('signing out and deleting', () {
    Future<(ScannerSession, _Backend, MemorySecretStore)> signedIn(
        FutureOr<http.Response> Function(http.Request) then) async {
      var first = true;
      final backend = _Backend((request) {
        if (first) {
          first = false;
          return _json(200, _tokens('access-1', _refresh2));
        }
        return then(request);
      });
      final store = _storedSession();
      final session = _session(backend, store: store);
      await session.restore();
      await session.accessToken();
      return (session, backend, store);
    }

    test('sign-out ends the session on the backend, then here', () async {
      final (session, backend, store) =
          await signedIn((_) => http.Response('', 204));
      await session.signOut();
      final request = backend.requests.last;
      expect('${request.method} ${request.url}', 'DELETE $_base/api/session');
      expect(request.headers['Authorization'], 'Bearer access-1');
      expect((session.state as SignedOut).reason, SignedOutReason.signedOut);
      expect(store.values, isEmpty);
    });

    test('sign-out without network still signs out here', () async {
      final (session, _, store) =
          await signedIn((_) => throw const SocketException('down'));
      await session.signOut();
      expect(session.state, isA<SignedOut>());
      expect(store.values, isEmpty);
    });

    test('"Delete my data" deletes on the backend, then signs out', () async {
      final (session, backend, store) =
          await signedIn((_) => http.Response('', 204));
      expect(await session.deleteMyData(), DeleteResult.deleted);
      final request = backend.requests.last;
      expect('${request.method} ${request.url}', 'DELETE $_base/api/me');
      expect(request.headers['Authorization'], 'Bearer access-1');
      expect(request.body, isEmpty, reason: 'the token alone says who');
      expect((session.state as SignedOut).reason, SignedOutReason.deleted);
      expect(store.values, isEmpty);
    });

    test('a deletion not confirmed keeps the person signed in', () async {
      for (final answer in <http.Response Function()>[
        () => _json(500, {}),
        () => http.Response('', 200),
        () => throw const SocketException('down'),
      ]) {
        final (session, _, store) = await signedIn((_) => answer());
        expect(await session.deleteMyData(), DeleteResult.failed);
        expect(session.state, isA<SignedIn>());
        expect(store.values[ScannerSession.refreshTokenKey], _refresh2);
      }
    });

    test('a refused token is refreshed once before deleting', () async {
      var n = 0;
      final (session, backend, _) = await signedIn((request) {
        if (request.url.path.endsWith('/refresh')) {
          return _json(200, _tokens('access-2', 'fqr_${'c' * 43}'));
        }
        return n++ == 0 ? http.Response('', 401) : http.Response('', 204);
      });
      expect(await session.deleteMyData(), DeleteResult.deleted);
      expect(backend.paths.skip(1), [
        'DELETE /scanner/api/me',
        'POST /scanner/api/session/refresh',
        'DELETE /scanner/api/me',
      ]);
      expect(backend.requests.last.headers['Authorization'], 'Bearer access-2');
    });
  });
  group('official or test checks', () {
    ApiEnvironment? environmentOf(ScannerSession s) =>
        (s.state as SignedIn?)?.environment;

    test('the setting comes with the tokens and is kept for the next start',
        () async {
      final backend = _Backend((_) => _json(
          200,
          _tokens('access-1', _refresh1,
              user: {'environment': 'sandbox', 'sandbox_available': true})));
      final store = MemorySecretStore();
      final session = _session(backend, store: store);
      await session.exchange(_code, device: 'Android phone');
      expect(environmentOf(session), ApiEnvironment.sandbox);
      expect((session.state as SignedIn).sandboxAvailable, isTrue);

      final restarted = _session(backend, store: store);
      await restarted.restore();
      expect(environmentOf(restarted), ApiEnvironment.sandbox);
      expect((restarted.state as SignedIn).sandboxAvailable, isTrue);
    });

    test('a missing or unknown setting is official checks', () async {
      for (final user in <Map<String, Object?>>[
        {},
        {'environment': 'live'},
        {'environment': 'Sandbox'},
        {'environment': 1},
        {'sandbox_available': 'yes'},
      ]) {
        final backend =
            _Backend((_) => _json(200, _tokens('access-1', _refresh1, user: user)));
        final session = _session(backend);
        await session.exchange(_code, device: 'Android phone');
        expect(environmentOf(session), ApiEnvironment.production,
            reason: '$user');
        expect((session.state as SignedIn).sandboxAvailable, isFalse,
            reason: '$user');
      }
    });

    test('choosing test checks: one PUT with the token, the answer kept',
        () async {
      final backend = _Backend((request) => request.method == 'PUT'
          ? _json(200, {'environment': 'sandbox', 'sandbox_available': true})
          : _json(200,
              _tokens('access-1', _refresh1, user: {'sandbox_available': true})));
      final store = MemorySecretStore();
      final session = _session(backend, store: store);
      await session.exchange(_code, device: 'Android phone');

      expect(await session.chooseEnvironment(ApiEnvironment.sandbox),
          EnvironmentChoice.changed);
      final put = backend.requests.last;
      expect(put.method, 'PUT');
      expect(put.url.toString(), '$_base/api/me/environment');
      expect(put.headers['Authorization'], 'Bearer access-1');
      expect(jsonDecode(put.body), {'environment': 'sandbox'});
      expect(environmentOf(session), ApiEnvironment.sandbox);
      expect(store.values[ScannerSession.environmentKey], 'sandbox');
    });

    test('409: test checks unavailable, nothing changed', () async {
      final backend = _Backend((request) => request.method == 'PUT'
          ? _json(409, {
              'errors': [
                {'status': '409', 'code': 'environment-unavailable'}
              ]
            })
          : _json(200,
              _tokens('access-1', _refresh1, user: {'sandbox_available': true})));
      final session = _session(backend);
      await session.exchange(_code, device: 'Android phone');
      expect(await session.chooseEnvironment(ApiEnvironment.sandbox),
          EnvironmentChoice.unavailable);
      expect(environmentOf(session), ApiEnvironment.production);
      expect((session.state as SignedIn).sandboxAvailable, isFalse);
    });

    test('no answer, an error or a strange answer: failed, nothing changed',
        () async {
      for (final answer in <FutureOr<http.Response> Function()>[
        () => throw const SocketException('offline'),
        () => _json(500, {}),
        () => _json(422, {}),
        () => _json(200, {'environment': 'live'}),
        () => _json(200, ['sandbox']),
        () => http.Response('not json', 200),
      ]) {
        final backend = _Backend((request) => request.method == 'PUT'
            ? answer()
            : _json(200, _tokens('access-1', _refresh1)));
        final session = _session(backend);
        await session.exchange(_code, device: 'Android phone');
        expect(await session.chooseEnvironment(ApiEnvironment.sandbox),
            EnvironmentChoice.failed);
        expect(environmentOf(session), ApiEnvironment.production);
      }
    });

    test('an answer naming the other environment is not taken as done',
        () async {
      final backend = _Backend((request) => request.method == 'PUT'
          ? _json(200, {'environment': 'production', 'sandbox_available': true})
          : _json(200, _tokens('access-1', _refresh1)));
      final session = _session(backend);
      await session.exchange(_code, device: 'Android phone');
      expect(await session.chooseEnvironment(ApiEnvironment.sandbox),
          EnvironmentChoice.failed);
      // The copy follows what the backend says the setting is.
      expect(environmentOf(session), ApiEnvironment.production);
    });

    test('signed out: nothing is sent', () async {
      final backend = _Backend((_) => _json(200, {}));
      final session = _session(backend);
      expect(await session.chooseEnvironment(ApiEnvironment.sandbox),
          EnvironmentChoice.failed);
      expect(backend.requests, isEmpty);
    });

    test('signing out forgets the setting', () async {
      final backend = _Backend((request) => request.method == 'DELETE'
          ? http.Response('', 204)
          : _json(200, _tokens('access-1', _refresh1, user: {'environment': 'sandbox'})));
      final store = MemorySecretStore();
      final session = _session(backend, store: store);
      await session.exchange(_code, device: 'Android phone');
      await session.accessToken();
      await session.signOut();
      expect(store.values, isEmpty);
    });
  });

}

class _Broken implements SecretStore {
  @override
  Future<String?> read(String key) => throw StateError('keystore');

  @override
  Future<void> write(String key, String value) => throw StateError('keystore');

  @override
  Future<void> delete(String key) => throw StateError('keystore');
}
