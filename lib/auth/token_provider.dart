/// Where the bearer token for the FN QR Scanner backend comes from: the
/// person's own session (`ScannerSession`). The app holds no API credential.
abstract interface class TokenProvider {
  /// The bearer token to send, or null to send no `Authorization` header.
  Future<String?> accessToken();

  /// Called after a 401. Returns true when a new token may now be available,
  /// so that the request is worth sending once more.
  Future<bool> refreshAfterUnauthorized();
}
