import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io' show SocketException, TlsException;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../api/fn_reader_api_client.dart';
import '../config/api_config.dart';
import 'secret_store.dart';
import 'token_provider.dart';

/// Why the app is signed out, so that the sign-in screen can say it.
enum SignedOutReason {
  /// Never signed in on this phone, or the stored session was unusable.
  none,

  /// The person signed out.
  signedOut,

  /// The session ended (expired, ended on another device or by the
  /// operator, or its refresh token was refused).
  ended,

  /// Zanabler disabled or closed the account.
  deactivated,

  /// The person deleted their FN QR Scanner data.
  deleted,
}

/// Whether someone is signed in, and who.
sealed class SessionState {
  const SessionState();
}

final class SignedOut extends SessionState {
  const SignedOut([this.reason = SignedOutReason.none]);

  final SignedOutReason reason;
}

final class SignedIn extends SessionState {
  const SignedIn(
    this.name, {
    this.environment = ApiEnvironment.production,
    this.sandboxAvailable = false,
  });

  /// The Zanabler account's name; may be empty.
  final String name;

  /// The account's setting, kept by the backend: official checks
  /// (production) or test checks (sandbox). The backend reads it on every
  /// scan; this is the app's copy, to show it, refreshed from the backend's
  /// session answers (sign-in, each token refresh, the setting's own route).
  /// Never inferred from a scan's answer: the credential behind that answer
  /// decides its environment.
  final ApiEnvironment environment;

  /// Whether test checks can be chosen now.
  final bool sandboxAvailable;
}

/// The end of a change of the official / test checks setting.
enum EnvironmentChoice {
  changed,

  /// Test checks cannot be chosen now: nothing changed.
  unavailable,

  /// The backend could not be reached or did not confirm: nothing is known
  /// to have changed.
  failed,
}

/// The end of a sign-in attempt.
enum SignInResult {
  signedIn,

  /// The code was refused: too old (60 seconds), used already, or unknown.
  codeRefused,

  /// Zanabler disabled or closed the account.
  deactivated,

  /// The backend could not be reached or answered with an error.
  unavailable,
}

/// The end of a "Delete my data" request.
enum DeleteResult {
  deleted,

  /// The backend could not be reached or did not confirm: nothing is known to
  /// be deleted, and the person stays signed in.
  failed,
}

/// The person's session with the FN QR Scanner backend ([baseUrl] is
/// `https://…/scanner`).
///
/// The app holds no API credential. After the person signs in with Zanabler
/// in the system browser, the backend hands the app a one-time code through
/// its verified link; the app trades it for a short-lived access token (in
/// memory only) and a refresh token (in [SecretStore]: Android Keystore, iOS
/// Keychain). Each refresh token is used once and replaced; a refused one
/// signs the person out.
class ScannerSession extends ChangeNotifier implements TokenProvider {
  ScannerSession({
    required Uri baseUrl,
    required SecretStore store,
    required Duration timeout,
    bool allowHttp = false,
    http.Client? httpClient,
    DateTime Function()? now,
  })  : _base = baseUrl.toString().replaceFirst(RegExp(r'/+$'), ''),
        _baseUrl = baseUrl,
        _store = store,
        _timeout = timeout,
        _allowHttp = allowHttp,
        _http = httpClient ?? http.Client(),
        _now = now ?? DateTime.now;

  static const String refreshTokenKey = 'scanner.refresh_token';
  static const String nameKey = 'scanner.name';
  static const String environmentKey = 'scanner.environment';
  static const String sandboxAvailableKey = 'scanner.sandbox_available';

  /// The backend the stored token belongs to: a token is never sent to
  /// another server, even if a later build points elsewhere.
  static const String baseKey = 'scanner.base';

  /// An access token is renewed this long before it expires.
  static const Duration expiryMargin = Duration(seconds: 60);

  /// One-time codes are 32 random bytes, base64url without padding.
  static final RegExp _codePattern = RegExp(r'^[A-Za-z0-9_-]{43}$');
  static final RegExp _refreshPattern = RegExp(r'^fqr_[A-Za-z0-9_-]{43}$');

  final String _base;
  final Uri _baseUrl;
  final SecretStore _store;
  final Duration _timeout;
  final bool _allowHttp;
  final http.Client _http;
  final DateTime Function() _now;

  SessionState _state = const SignedOut();
  String? _accessToken;
  DateTime? _renewAt;
  Future<String?>? _refreshing;

  SessionState get state => _state;

  /// Whether requests may go to [baseUrl]: https, or http in debug builds
  /// against a local server.
  bool get _secure =>
      _baseUrl.scheme == 'https' || (_allowHttp && _baseUrl.scheme == 'http');

  /// `<base>/auth/start`: opened in the system browser to sign in with
  /// Zanabler (`create`: open Zanabler's sign-up page).
  Uri signInUri({bool create = false, String? locale}) {
    final query = {
      if (create) 'create': '1',
      if (locale == 'en' || locale == 'fr') 'locale': locale!,
    };
    final start = Uri.parse('$_base/auth/start');
    return query.isEmpty ? start : start.replace(queryParameters: query);
  }

  /// The one-time code in [link], when it is this backend's sign-in link
  /// (`<base>/app/signed-in?code=…`); null for any other address.
  String? codeFrom(Uri link) {
    final expected = Uri.parse('$_base/app/signed-in');
    if (link.scheme != expected.scheme ||
        link.host.toLowerCase() != expected.host.toLowerCase() ||
        link.port != expected.port ||
        link.path != expected.path) {
      return null;
    }
    final code = link.queryParameters['code'];
    return code != null && _codePattern.hasMatch(code) ? code : null;
  }

  /// Reads the stored session, if any. The access token is fetched when a
  /// request first needs one.
  Future<void> restore() async {
    final token = await _read(refreshTokenKey);
    final base = await _read(baseKey);
    if (token == null || !_refreshPattern.hasMatch(token) || base != _base) {
      if (token != null) await _forget();
      _set(const SignedOut());
      return;
    }
    _set(SignedIn(
      await _read(nameKey) ?? '',
      environment: ApiEnvironment.parse(await _read(environmentKey)) ??
          ApiEnvironment.production,
      sandboxAvailable: await _read(sandboxAvailableKey) == '1',
    ));
  }

  /// Trades a one-time sign-in [code] for this device's tokens.
  Future<SignInResult> exchange(String code, {required String device}) async {
    if (!_codePattern.hasMatch(code) || !_secure) return SignInResult.codeRefused;
    final http.Response response;
    try {
      response = await _post('/api/session', {'code': code, 'device': device});
    } on ApiTransportException catch (e) {
      _log('Sign-in: no answer ($e)');
      return SignInResult.unavailable;
    }
    if (response.statusCode == 200 && await _accept(response)) {
      return SignInResult.signedIn;
    }
    final error = _error(response);
    _log('Sign-in refused: HTTP ${response.statusCode} ($error)');
    if (response.statusCode == 403 && error == 'account_deactivated') {
      return SignInResult.deactivated;
    }
    return response.statusCode == 400 || response.statusCode == 422
        ? SignInResult.codeRefused
        : SignInResult.unavailable;
  }

  @override
  Future<String?> accessToken() {
    final token = _accessToken;
    final renewAt = _renewAt;
    if (token != null && renewAt != null && _now().isBefore(renewAt)) {
      return Future.value(token);
    }
    if (_state is! SignedIn) return Future.value(null);
    // Requests that need a token at the same time share one refresh: two
    // refreshes with the same token would end the session (reuse).
    return _refreshing ??= _refresh().whenComplete(() => _refreshing = null);
  }

  @override
  Future<bool> refreshAfterUnauthorized() async {
    _accessToken = null;
    _renewAt = null;
    return _state is SignedIn;
  }

  /// Ends this device's session on the backend, then forgets it here, even
  /// when the backend cannot be reached.
  Future<void> signOut() async {
    final token = _accessToken;
    if (token != null && _secure) {
      try {
        await _send('DELETE', '/api/session', token);
      } on ApiTransportException catch (e) {
        _log('Sign-out: no answer ($e); signed out on this phone only');
      }
    }
    await _forget();
    _set(const SignedOut(SignedOutReason.signedOut));
  }

  /// Deletes the person's FN QR Scanner data (`DELETE <base>/api/me`). Their
  /// Zanabler account is not touched.
  Future<DeleteResult> deleteMyData() async {
    var token = await _tokenOrNull();
    if (token == null) return DeleteResult.failed;
    try {
      var response = await _send('DELETE', '/api/me', token);
      if (response.statusCode == 401 && await refreshAfterUnauthorized()) {
        token = await _tokenOrNull();
        if (token == null) return DeleteResult.failed;
        response = await _send('DELETE', '/api/me', token);
      }
      if (response.statusCode != 204) {
        _log('Delete my data refused: HTTP ${response.statusCode}');
        return DeleteResult.failed;
      }
    } on ApiTransportException catch (e) {
      _log('Delete my data: no answer ($e)');
      return DeleteResult.failed;
    }
    await _forget();
    _set(const SignedOut(SignedOutReason.deleted));
    return DeleteResult.deleted;
  }

  /// Changes the account's setting: official checks ([ApiEnvironment.production])
  /// or test checks ([ApiEnvironment.sandbox]). The backend keeps it for every
  /// phone the person uses; scans never carry it.
  Future<EnvironmentChoice> chooseEnvironment(ApiEnvironment environment) async {
    if (_state is! SignedIn) return EnvironmentChoice.failed;
    var token = await _tokenOrNull();
    if (token == null) return EnvironmentChoice.failed;
    final body = {'environment': environment.name};
    try {
      var response = await _put('/api/me/environment', token, body);
      if (response.statusCode == 401 && await refreshAfterUnauthorized()) {
        token = await _tokenOrNull();
        if (token == null) return EnvironmentChoice.failed;
        response = await _put('/api/me/environment', token, body);
      }
      if (response.statusCode == 409) {
        await _keepSetting(sandboxAvailable: false);
        return EnvironmentChoice.unavailable;
      }
      final json = response.statusCode == 200 ? _decode(response) : null;
      final chosen = json is Map<String, Object?> && json['environment'] is String
          ? ApiEnvironment.parse(json['environment']! as String)
          : null;
      if (chosen == null) {
        _log('Environment change refused: HTTP ${response.statusCode}');
        return EnvironmentChoice.failed;
      }
      await _keepSetting(
        environment: chosen,
        sandboxAvailable: (json as Map<String, Object?>)['sandbox_available'] == true,
      );
      return chosen == environment
          ? EnvironmentChoice.changed
          : EnvironmentChoice.failed;
    } on ApiTransportException catch (e) {
      _log('Environment change: no answer ($e)');
      return EnvironmentChoice.failed;
    }
  }

  Future<void> _keepSetting({
    ApiEnvironment? environment,
    bool? sandboxAvailable,
  }) async {
    final state = _state;
    if (state is! SignedIn) return;
    final next = SignedIn(
      state.name,
      environment: environment ?? state.environment,
      sandboxAvailable: sandboxAvailable ?? state.sandboxAvailable,
    );
    try {
      await _store.write(environmentKey, next.environment.name);
      await _store.write(sandboxAvailableKey, next.sandboxAvailable ? '1' : '0');
    } on Object catch (e) {
      _log('Could not keep the setting: ${e.runtimeType}');
    }
    if (_state is SignedIn) _set(next);
  }

  Future<String?> _tokenOrNull() async {
    try {
      return await accessToken();
    } on ApiTransportException {
      return null;
    }
  }

  Future<String?> _refresh() async {
    final refreshToken = await _read(refreshTokenKey);
    if (refreshToken == null || !_secure) {
      await _endWith(SignedOutReason.ended);
      return null;
    }
    // Network trouble leaves the session as it is: the scan says "No
    // connection", and the next request tries again.
    final response =
        await _post('/api/session/refresh', {'refresh_token': refreshToken});
    if (response.statusCode == 200 && await _accept(response)) {
      return _accessToken;
    }
    final error = _error(response);
    _log('Refresh refused: HTTP ${response.statusCode} ($error)');
    if (response.statusCode == 403 && error == 'account_deactivated') {
      await _endWith(SignedOutReason.deactivated);
      return null;
    }
    if (response.statusCode == 400) {
      await _endWith(SignedOutReason.ended);
      return null;
    }
    throw ApiTransportException(
      TransportFailure.network,
      'session refresh answered HTTP ${response.statusCode}',
    );
  }

  /// Stores the tokens of a 200 answer. The refresh token is written before
  /// the access token is used: losing it would sign the person out.
  Future<bool> _accept(http.Response response) async {
    final json = _decode(response);
    if (json is! Map<String, Object?>) return false;
    final access = json['access_token'];
    final refresh = json['refresh_token'];
    final expiresIn = json['expires_in'];
    final type = json['token_type'];
    if (access is! String || access.isEmpty) return false;
    if (refresh is! String || !_refreshPattern.hasMatch(refresh)) return false;
    if (type is String && type.toLowerCase() != 'bearer') return false;
    final user = json['user'];
    final rawName = user is Map<String, Object?> ? user['name'] : null;
    final name = rawName is String ? _cleanName(rawName) : '';
    final rawEnvironment = user is Map<String, Object?> ? user['environment'] : null;
    final environment = (rawEnvironment is String
            ? ApiEnvironment.parse(rawEnvironment)
            : null) ??
        ApiEnvironment.production;
    final sandboxAvailable =
        user is Map<String, Object?> && user['sandbox_available'] == true;

    await _store.write(refreshTokenKey, refresh);
    await _store.write(baseKey, _base);
    await _store.write(nameKey, name);
    await _store.write(environmentKey, environment.name);
    await _store.write(sandboxAvailableKey, sandboxAvailable ? '1' : '0');

    final lifetime = Duration(
      seconds: expiresIn is int && expiresIn > 0 ? expiresIn : 300,
    );
    _accessToken = access;
    _renewAt = _now().add(
      lifetime > expiryMargin * 2 ? lifetime - expiryMargin : lifetime ~/ 2,
    );
    _set(SignedIn(
      name,
      environment: environment,
      sandboxAvailable: sandboxAvailable,
    ));
    return true;
  }

  Future<void> _endWith(SignedOutReason reason) async {
    await _forget();
    _set(SignedOut(reason));
  }

  Future<void> _forget() async {
    _accessToken = null;
    _renewAt = null;
    for (final key in const [
      refreshTokenKey,
      nameKey,
      baseKey,
      environmentKey,
      sandboxAvailableKey,
    ]) {
      try {
        await _store.delete(key);
      } on Object catch (e) {
        _log('Could not clear $key: ${e.runtimeType}');
      }
    }
  }

  Future<String?> _read(String key) async {
    try {
      return await _store.read(key);
    } on Object catch (e) {
      // Unreadable storage (for example after a restore to another phone):
      // treated as no session.
      _log('Could not read $key: ${e.runtimeType}');
      return null;
    }
  }

  void _set(SessionState state) {
    _state = state;
    notifyListeners();
  }

  Future<http.Response> _post(String path, Map<String, String> body) =>
      _guard(() => _http.post(
            Uri.parse('$_base$path'),
            headers: const {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          ));

  Future<http.Response> _send(String method, String path, String token) =>
      _guard(() async {
        final request = http.Request(method, Uri.parse('$_base$path'))
          ..headers['Authorization'] = 'Bearer $token'
          ..headers['Accept'] = 'application/json';
        return http.Response.fromStream(await _http.send(request));
      });

  Future<http.Response> _put(
    String path,
    String token,
    Map<String, String> body,
  ) =>
      _guard(() => _http.put(
            Uri.parse('$_base$path'),
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          ));

  Future<http.Response> _guard(Future<http.Response> Function() send) async {
    if (!_secure) {
      throw const ApiTransportException(
        TransportFailure.network,
        'the FN QR Scanner backend must use https',
      );
    }
    try {
      return await send().timeout(_timeout);
    } on TimeoutException catch (e) {
      throw ApiTransportException(TransportFailure.timeout, e);
    } on SocketException catch (e) {
      throw ApiTransportException(TransportFailure.network, e);
    } on TlsException catch (e) {
      throw ApiTransportException(TransportFailure.network, e);
    } on http.ClientException catch (e) {
      throw ApiTransportException(TransportFailure.network, e);
    }
  }

  /// The name as shown: control characters removed, at most 100 characters.
  static String _cleanName(String name) {
    final clean = name.replaceAll(RegExp(r'[\u0000-\u001f\u007f]'), '').trim();
    return clean.length > 100 ? clean.substring(0, 100) : clean;
  }

  static String? _error(http.Response response) {
    final json = _decode(response);
    return json is Map<String, Object?> && json['error'] is String
        ? json['error']! as String
        : null;
  }

  static Object? _decode(http.Response response) {
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      return null;
    }
  }

  // Statuses and error codes only: never a code, a token or a name.
  static void _log(String message) =>
      developer.log(message, name: 'fn_qr_scanner.session');

  @visibleForTesting
  String get base => _base;
}
