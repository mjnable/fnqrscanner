/// How the app authenticates to the server at [ApiConfig.baseUrl].
enum AuthMode {
  /// Sends a bearer access token supplied at build time (`FN_API_DEV_TOKEN`).
  /// For development only: such tokens expire after about an hour and are
  /// readable by anyone who has the build.
  devToken,

  /// Sends no credentials. For a proxy that adds them server-side.
  none,
}

/// FN Reader API connection settings, read from `--dart-define` values so
/// that nothing about the connection lives in UI code.
class ApiConfig {
  const ApiConfig({
    required this.baseUrl,
    required this.authMode,
    required this.devAccessToken,
    required this.requestTimeout,
    this.rawAuthMode,
  });

  /// FN Reader API asks clients to wait at least 70 seconds for an invoice
  /// check: the registry (SYGDEF) behind it can be slow.
  static const Duration minimumTimeout = Duration(seconds: 70);

  static const String defaultBaseUrl = 'https://fnreaderapi.com';

  final Uri baseUrl;
  final AuthMode authMode;
  final String devAccessToken;
  final Duration requestTimeout;

  /// The `FN_API_AUTH` value as given, kept to report unknown values.
  final String? rawAuthMode;

  factory ApiConfig.fromEnvironment() {
    const base = String.fromEnvironment(
      'FN_API_BASE_URL',
      defaultValue: defaultBaseUrl,
    );
    const auth = String.fromEnvironment('FN_API_AUTH', defaultValue: 'dev-token');
    const token = String.fromEnvironment('FN_API_DEV_TOKEN');
    const timeoutSeconds = int.fromEnvironment(
      'FN_API_TIMEOUT_SECONDS',
      defaultValue: 75,
    );

    const timeout = Duration(seconds: timeoutSeconds);
    return ApiConfig(
      baseUrl: Uri.parse(base.trim()),
      authMode: auth == 'none' ? AuthMode.none : AuthMode.devToken,
      devAccessToken: token.trim(),
      requestTimeout: timeout < minimumTimeout ? minimumTimeout : timeout,
      rawAuthMode: auth,
    );
  }

  /// Configuration mistakes worth showing to a developer (debug builds only).
  List<String> get problems {
    final problems = <String>[];
    if (!baseUrl.hasScheme || baseUrl.host.isEmpty) {
      problems.add('FN_API_BASE_URL is not an absolute URL: "$baseUrl".');
    } else if (baseUrl.scheme != 'https') {
      problems.add('FN_API_BASE_URL should use https.');
    }
    if (rawAuthMode != null &&
        rawAuthMode != 'dev-token' &&
        rawAuthMode != 'none') {
      problems.add(
        'FN_API_AUTH must be "dev-token" or "none"; using "dev-token".',
      );
    }
    if (authMode == AuthMode.devToken && devAccessToken.isEmpty) {
      problems.add(
        'FN_API_DEV_TOKEN is empty: verification requests will be refused '
        '(401). See README, "Configure the API connection".',
      );
    }
    return problems;
  }
}
