import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpDate, HttpException, SocketException, TlsException;

import 'package:http/http.dart' as http;

import '../auth/token_provider.dart';
import '../config/api_config.dart';

/// An HTTP answer from FN Reader API, before any interpretation.
class ApiResponse {
  const ApiResponse({
    required this.statusCode,
    required this.json,
    required this.retryAfter,
  });

  final int statusCode;

  /// The decoded JSON body, or null when the body is empty or not JSON.
  final Object? json;

  /// The `Retry-After` header as a duration, when present and readable.
  final Duration? retryAfter;
}

enum TransportFailure { network, timeout }

/// The request got no HTTP answer at all.
class ApiTransportException implements Exception {
  const ApiTransportException(this.kind, this.cause);

  final TransportFailure kind;
  final Object cause;

  @override
  String toString() =>
      'ApiTransportException(${kind.name}: ${cause.runtimeType})';
}

/// Talks to FN Reader API. Knows the HTTP contract (paths, headers,
/// encoding, timeout, 401 handling) but not what the answers mean.
class FnReaderApiClient {
  FnReaderApiClient({
    required ApiConfig config,
    required TokenProvider tokens,
    http.Client? httpClient,
    DateTime Function()? now,
  })  : _config = config,
        _tokens = tokens,
        _http = httpClient ?? http.Client(),
        _now = now ?? DateTime.now;

  static const String jsonApiMediaType = 'application/vnd.api+json';

  final ApiConfig _config;
  final TokenProvider _tokens;
  final http.Client _http;
  final DateTime Function() _now;

  /// `GET /api/invoices?filter[qr]=<URL-encoded QR text>`: the QR text goes
  /// in unchanged, only percent-encoded. With [AuthMode.session], the FN QR
  /// Scanner backend's `GET /scanner/api/invoices?qr=…`, which answers in the
  /// same shape.
  Uri scanInvoiceUri(String qrText) {
    final base = _config.baseUrl.toString().replaceFirst(RegExp(r'/+$'), '');
    final parameter = _config.usesSession ? 'qr' : 'filter%5Bqr%5D';
    return Uri.parse(
      '$base/api/invoices?$parameter=${Uri.encodeComponent(qrText)}',
    );
  }

  /// Verifies the invoice of a scanned QR code (operation `scanInvoice`).
  ///
  /// Throws [ApiTransportException] when no HTTP answer arrives.
  Future<ApiResponse> scanInvoice(String qrText) async {
    final uri = scanInvoiceUri(qrText);
    var response = await _get(uri);
    if (response.statusCode == 401 &&
        await _tokens.refreshAfterUnauthorized()) {
      response = await _get(uri);
    }
    return response;
  }

  Future<ApiResponse> _get(Uri uri) async {
    final token = await _tokens.accessToken();
    final headers = <String, String>{
      'Accept': jsonApiMediaType,
      if (token != null) 'Authorization': 'Bearer $token',
    };

    final http.Response response;
    try {
      response = await _http
          .get(uri, headers: headers)
          .timeout(_config.requestTimeout);
    } on TimeoutException catch (e) {
      throw ApiTransportException(TransportFailure.timeout, e);
    } on SocketException catch (e) {
      throw ApiTransportException(TransportFailure.network, e);
    } on TlsException catch (e) {
      throw ApiTransportException(TransportFailure.network, e);
    } on http.ClientException catch (e) {
      throw ApiTransportException(TransportFailure.network, e);
    }

    return ApiResponse(
      statusCode: response.statusCode,
      json: _decodeJson(response.bodyBytes),
      retryAfter: parseRetryAfter(response.headers['retry-after'], _now()),
    );
  }

  static Object? _decodeJson(List<int> bytes) {
    if (bytes.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(bytes));
    } on FormatException {
      return null;
    }
  }

  /// Reads `Retry-After`: delay-seconds (what FN Reader API documents) or,
  /// leniently, an HTTP date.
  static Duration? parseRetryAfter(String? value, DateTime now) {
    if (value == null) return null;
    final trimmed = value.trim();
    final seconds = int.tryParse(trimmed);
    if (seconds != null) return Duration(seconds: seconds < 0 ? 0 : seconds);
    try {
      final wait = HttpDate.parse(trimmed).difference(now.toUtc());
      return wait.isNegative ? Duration.zero : wait;
    } on FormatException {
      return null;
    } on HttpException {
      return null;
    }
  }
}
