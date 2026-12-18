import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io' show SocketException, TlsException;

import 'package:http/http.dart' as http;

import '../api/fn_reader_api_client.dart';
import 'token_provider.dart';

/// Gets bearer tokens itself, with an API credential's client ID and secret
/// (OAuth 2.0 client credentials, `POST /oauth/token`).
///
/// **Development only.** The secret is compiled into the build, so anyone
/// who has the build can extract it and use the credential. Never distribute
/// a build made with it: `ApiConfig` refuses this mode in release builds.
class ClientCredentialsTokenProvider implements TokenProvider {
  ClientCredentialsTokenProvider({
    required Uri baseUrl,
    required String clientId,
    required String clientSecret,
    required Duration timeout,
    http.Client? httpClient,
    DateTime Function()? now,
  })  : _tokenUri = tokenUriFor(baseUrl),
        _clientId = clientId,
        _clientSecret = clientSecret,
        _timeout = timeout,
        _http = httpClient ?? http.Client(),
        _now = now ?? DateTime.now;

  /// A token is renewed this long before it expires, so that it does not
  /// expire on the way to the API.
  static const Duration expiryMargin = Duration(seconds: 60);

  /// Used when the token endpoint gives no `expires_in`.
  static const Duration defaultLifetime = Duration(minutes: 5);

  final Uri _tokenUri;
  final String _clientId;
  final String _clientSecret;
  final Duration _timeout;
  final http.Client _http;
  final DateTime Function() _now;

  String? _token;
  DateTime? _renewAt;
  Future<String?>? _pending;

  /// `<base>/oauth/token`.
  static Uri tokenUriFor(Uri baseUrl) {
    final base = baseUrl.toString().replaceFirst(RegExp(r'/+$'), '');
    return Uri.parse('$base/oauth/token');
  }

  @override
  Future<String?> accessToken() {
    final token = _token;
    final renewAt = _renewAt;
    if (token != null && renewAt != null && _now().isBefore(renewAt)) {
      return Future.value(token);
    }
    // Requests that need a token at the same time share one exchange.
    return _pending ??= _fetch().whenComplete(() => _pending = null);
  }

  @override
  Future<bool> refreshAfterUnauthorized() async {
    // The token was refused (expired early, or the credential was revoked):
    // the retry gets a new one.
    _token = null;
    _renewAt = null;
    return true;
  }

  Future<String?> _fetch() async {
    final http.Response response;
    try {
      response = await _http
          .post(
            _tokenUri,
            headers: {
              'Authorization': _basicAuthorization(_clientId, _clientSecret),
              'Accept': 'application/json',
              'Content-Type': 'application/x-www-form-urlencoded',
            },
            body: 'grant_type=client_credentials',
          )
          .timeout(_timeout);
    } on TimeoutException catch (e) {
      throw ApiTransportException(TransportFailure.timeout, e);
    } on SocketException catch (e) {
      throw ApiTransportException(TransportFailure.network, e);
    } on TlsException catch (e) {
      throw ApiTransportException(TransportFailure.network, e);
    } on http.ClientException catch (e) {
      throw ApiTransportException(TransportFailure.network, e);
    }

    final token = _readToken(response);
    if (token == null) {
      // No token: the request goes without one, the API answers 401 and the
      // app shows "App not authorised". Only the status and the OAuth error
      // code are logged, never the credential or a token.
      developer.log(
        'Token request refused: HTTP ${response.statusCode}'
        '${_oauthError(response)}',
        name: 'fn.auth',
      );
      _token = null;
      _renewAt = null;
      return null;
    }

    final lifetime = token.$2 ?? defaultLifetime;
    final usable =
        lifetime > expiryMargin * 2 ? lifetime - expiryMargin : lifetime ~/ 2;
    _token = token.$1;
    _renewAt = _now().add(usable);
    return token.$1;
  }

  /// RFC 6749 section 2.3.1: both parts form-encoded, then Base64.
  static String _basicAuthorization(String id, String secret) {
    final pair = '${Uri.encodeQueryComponent(id)}:'
        '${Uri.encodeQueryComponent(secret)}';
    return 'Basic ${base64.encode(utf8.encode(pair))}';
  }

  /// The access token and its lifetime from a 200 answer, or null.
  static (String, Duration?)? _readToken(http.Response response) {
    if (response.statusCode != 200) return null;
    final json = _decode(response);
    if (json is! Map<String, Object?>) return null;
    final token = json['access_token'];
    if (token is! String || token.isEmpty) return null;
    final tokenType = json['token_type'];
    if (tokenType is String && tokenType.toLowerCase() != 'bearer') return null;
    final expiresIn = json['expires_in'];
    final seconds = expiresIn is num
        ? expiresIn.toInt()
        : (expiresIn is String ? int.tryParse(expiresIn) : null);
    return (
      token,
      seconds != null && seconds > 0 ? Duration(seconds: seconds) : null,
    );
  }

  static String _oauthError(http.Response response) {
    final json = _decode(response);
    if (json is Map<String, Object?> && json['error'] is String) {
      return ' (${json['error']})';
    }
    return '';
  }

  static Object? _decode(http.Response response) {
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      return null;
    }
  }
}
