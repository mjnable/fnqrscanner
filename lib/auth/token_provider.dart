/// Where the bearer token for FN Reader API comes from.
///
/// FN Reader API only offers OAuth 2.0 client credentials: a client ID and
/// *secret* exchanged at `POST /oauth/token`. That secret must never ship in
/// a distributed app: the one implementation that performs the exchange,
/// `ClientCredentialsTokenProvider`, is for development builds only. A
/// production implementation needs either a server you run that holds the
/// secret (a token broker, or a proxy used with [NoAuthTokenProvider]) or a
/// mobile-safe credential type added to the API. See README.
abstract interface class TokenProvider {
  /// The bearer token to send, or null to send no `Authorization` header.
  Future<String?> accessToken();

  /// Called after a 401. Returns true when a new token may now be available,
  /// so that the request is worth sending once more.
  Future<bool> refreshAfterUnauthorized();
}

/// Sends a fixed access token supplied at build time. Development only:
/// the token expires (about an hour) and cannot be refreshed.
class StaticTokenProvider implements TokenProvider {
  const StaticTokenProvider(this._token);

  final String _token;

  @override
  Future<String?> accessToken() async => _token.isEmpty ? null : _token;

  @override
  Future<bool> refreshAfterUnauthorized() async => false;
}

/// Sends no credentials: for a proxy that authenticates on the app's behalf.
class NoAuthTokenProvider implements TokenProvider {
  const NoAuthTokenProvider();

  @override
  Future<String?> accessToken() async => null;

  @override
  Future<bool> refreshAfterUnauthorized() async => false;
}
