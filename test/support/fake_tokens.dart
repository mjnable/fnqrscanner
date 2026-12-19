import 'package:fn_qr_scanner/auth/token_provider.dart';

/// A fixed access token, for tests.
class StaticTokenProvider implements TokenProvider {
  const StaticTokenProvider(this._token);

  final String _token;

  @override
  Future<String?> accessToken() async => _token.isEmpty ? null : _token;

  @override
  Future<bool> refreshAfterUnauthorized() async => false;
}

/// No access token, for tests.
class NoAuthTokenProvider implements TokenProvider {
  const NoAuthTokenProvider();

  @override
  Future<String?> accessToken() async => null;

  @override
  Future<bool> refreshAfterUnauthorized() async => false;
}
