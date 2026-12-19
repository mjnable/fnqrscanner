/// How the app authenticates to the server at [ApiConfig.baseUrl].
enum AuthMode {
  /// Sends a bearer access token supplied at build time (`FN_API_DEV_TOKEN`).
  /// For development only: such tokens expire after about an hour and are
  /// readable by anyone who has the build.
  devToken,

  /// Gets its own tokens with an API credential's client ID and secret
  /// (`FN_API_CLIENT_ID`, `FN_API_CLIENT_SECRET`), renewing them as needed.
  /// For development only: the secret is compiled into the build, so anyone
  /// who has the build can extract it. Refused in release builds.
  clientCredentials,

  /// Sends no credentials. For a proxy that adds them server-side.
  none,

  /// Signs people in with their Zanabler account through the FN QR Scanner
  /// backend ([ApiConfig.baseUrl] is then `…/scanner`). The app holds no
  /// API credential: only the person's own tokens, in secure storage. The
  /// mode for release builds.
  session;

  /// The mode named [value] (`dev-token`, `client-credentials`, `none` or
  /// `session`), or null.
  static AuthMode? parse(String? value) => switch (value?.trim()) {
        'dev-token' => AuthMode.devToken,
        'client-credentials' => AuthMode.clientCredentials,
        'none' => AuthMode.none,
        'session' => AuthMode.session,
        _ => null,
      };
}

/// The FN Reader API environment a build is made for. The API decides the
/// environment from the credential behind the token, and says which one
/// answered (`meta.environment`); the app only checks that it is this one.
enum ApiEnvironment {
  /// Test results from the DGI's development SYGDEF: never official ones.
  sandbox,

  /// Official results from the DGI's live SYGDEF.
  production;

  /// The environment named [value] (`sandbox` or `production`), or null.
  static ApiEnvironment? parse(String? value) => switch (value?.trim()) {
        'sandbox' => ApiEnvironment.sandbox,
        'production' => ApiEnvironment.production,
        _ => null,
      };
}

/// FN Reader API connection settings, read from `--dart-define` values so
/// that nothing about the connection lives in UI code.
class ApiConfig {
  const ApiConfig({
    required this.baseUrl,
    required this.authMode,
    required this.devAccessToken,
    required this.requestTimeout,
    this.clientId = '',
    this.clientSecret = '',
    this.isReleaseBuild = false,
    this.environment = ApiEnvironment.production,
    this.rawAuthMode,
    this.rawEnvironment,
    Uri? zanablerUrl,
  }) : _zanablerUrl = zanablerUrl;

  static const String defaultZanablerUrl = 'https://zanabler.com';

  final Uri? _zanablerUrl;

  /// Zanabler, where people manage or close their account
  /// (`FN_ZANABLER_URL`). The app never changes account details itself.
  Uri get zanablerUrl => _zanablerUrl ?? Uri.parse(defaultZanablerUrl);

  /// Whether people sign in with their Zanabler account ([AuthMode.session]).
  bool get usesSession => authMode == AuthMode.session;

  /// FN Reader API asks clients to wait at least 70 seconds for an invoice
  /// check: the registry (SYGDEF) behind it can be slow.
  static const Duration minimumTimeout = Duration(seconds: 70);

  static const String defaultBaseUrl = 'https://fnreaderapi.com';

  final Uri baseUrl;
  final AuthMode authMode;
  final String devAccessToken;
  final Duration requestTimeout;

  /// The API credential for [AuthMode.clientCredentials]. Development only.
  final String clientId;
  final String clientSecret;

  /// Whether this is a release build (`flutter build --release`), where
  /// [AuthMode.clientCredentials] is refused.
  final bool isReleaseBuild;

  /// Whether the app may use [clientId] and [clientSecret]: only in debug
  /// and profile builds, so that no release build ever works with a
  /// credential anyone could extract from it.
  bool get allowsClientCredentials =>
      authMode == AuthMode.clientCredentials && !isReleaseBuild;

  /// The environment this build expects answers from (`FN_API_ENVIRONMENT`).
  /// Production unless the build says `sandbox`.
  final ApiEnvironment environment;

  /// The `FN_API_AUTH` value as given, kept to report unknown values.
  final String? rawAuthMode;

  /// The `FN_API_ENVIRONMENT` value as given, kept to report unknown values.
  final String? rawEnvironment;

  factory ApiConfig.fromEnvironment() {
    const base = String.fromEnvironment(
      'FN_API_BASE_URL',
      defaultValue: defaultBaseUrl,
    );
    const auth =
        String.fromEnvironment('FN_API_AUTH', defaultValue: 'dev-token');
    const token = String.fromEnvironment('FN_API_DEV_TOKEN');
    const clientId = String.fromEnvironment('FN_API_CLIENT_ID');
    const clientSecret = String.fromEnvironment('FN_API_CLIENT_SECRET');
    const zanabler = String.fromEnvironment(
      'FN_ZANABLER_URL',
      defaultValue: defaultZanablerUrl,
    );
    const environment = String.fromEnvironment(
      'FN_API_ENVIRONMENT',
      defaultValue: 'production',
    );
    const timeoutSeconds = int.fromEnvironment(
      'FN_API_TIMEOUT_SECONDS',
      defaultValue: 75,
    );

    const timeout = Duration(seconds: timeoutSeconds);
    return ApiConfig(
      baseUrl: Uri.parse(base.trim()),
      authMode: AuthMode.parse(auth) ?? AuthMode.devToken,
      devAccessToken: token.trim(),
      clientId: clientId.trim(),
      clientSecret: clientSecret.trim(),
      isReleaseBuild: const bool.fromEnvironment('dart.vm.product'),
      requestTimeout: timeout < minimumTimeout ? minimumTimeout : timeout,
      // An unknown value is production, the environment of real invoices;
      // the mistake is reported in debug builds.
      environment:
          ApiEnvironment.parse(environment) ?? ApiEnvironment.production,
      rawAuthMode: auth,
      rawEnvironment: environment,
      zanablerUrl: Uri.tryParse(zanabler.trim()),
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
    if (rawAuthMode != null && AuthMode.parse(rawAuthMode) == null) {
      problems.add(
        'FN_API_AUTH must be "dev-token", "client-credentials", "none" or '
        '"session"; '
        'using "dev-token".',
      );
    }
    if (rawEnvironment != null &&
        ApiEnvironment.parse(rawEnvironment) == null) {
      problems.add(
        'FN_API_ENVIRONMENT must be "sandbox" or "production"; using "production".',
      );
    }
    if (authMode == AuthMode.devToken && devAccessToken.isEmpty) {
      problems.add(
        'FN_API_DEV_TOKEN is empty: verification requests will be refused '
        '(401). See README, "Configure the API connection".',
      );
    }
    if (authMode == AuthMode.clientCredentials) {
      if (isReleaseBuild) {
        problems.add(
          'FN_API_AUTH=client-credentials is refused in release builds: '
          'the secret could be extracted from the app. Use a debug build.',
        );
      } else if (clientId.isEmpty || clientSecret.isEmpty) {
        problems.add(
          'FN_API_CLIENT_ID or FN_API_CLIENT_SECRET is empty: verification '
          'requests will be refused (401). See README, "Configure the API '
          'connection".',
        );
      }
    }
    if (authMode == AuthMode.session) {
      if (!baseUrl.path.replaceFirst(RegExp(r'/+$'), '').endsWith('/scanner')) {
        problems.add(
          'FN_API_AUTH=session needs the FN QR Scanner backend: FN_API_BASE_URL '
          'should end with /scanner (for example https://fnreaderapi.com/scanner).',
        );
      }
      if (zanablerUrl.scheme != 'https' || zanablerUrl.host.isEmpty) {
        problems.add('FN_ZANABLER_URL should be an https address.');
      }
    }
    return problems;
  }
}
