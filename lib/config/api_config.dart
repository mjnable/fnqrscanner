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

/// Connection settings, read from `--dart-define` values so that nothing
/// about the connection lives in UI code.
///
/// The app talks only to the FN QR Scanner backend ([baseUrl], `…/scanner`),
/// with the person's own session after they sign in with their Zanabler
/// account. It holds no API credential: the backend holds the scanner's.
class ApiConfig {
  const ApiConfig({
    required this.baseUrl,
    required this.requestTimeout,
    this.isReleaseBuild = false,
    this.environment = ApiEnvironment.production,
    this.rawEnvironment,
    this.retiredSettings = const [],
    Uri? zanablerUrl,
  }) : _zanablerUrl = zanablerUrl;

  static const String defaultZanablerUrl = 'https://zanabler.com';

  static const String defaultBaseUrl = 'https://fnreaderapi.com/scanner';

  /// FN Reader API asks clients to wait at least 70 seconds for an invoice
  /// check: the registry (SYGDEF) behind it can be slow.
  static const Duration minimumTimeout = Duration(seconds: 70);

  /// The FN QR Scanner backend (`FN_API_BASE_URL`), ending with `/scanner`.
  final Uri baseUrl;
  final Duration requestTimeout;

  /// Whether this is a release build (`flutter build --release`): only https
  /// then, whatever [baseUrl] says.
  final bool isReleaseBuild;

  /// The environment this build expects answers from (`FN_API_ENVIRONMENT`).
  /// Production unless the build says `sandbox`.
  final ApiEnvironment environment;

  /// The `FN_API_ENVIRONMENT` value as given, kept to report unknown values.
  final String? rawEnvironment;

  /// Settings from the time the app called FN Reader API itself, with a
  /// token or a credential compiled into the build, that this build still
  /// sets. They are ignored; debug builds say so.
  final List<String> retiredSettings;

  final Uri? _zanablerUrl;

  /// Zanabler, where people manage or close their account
  /// (`FN_ZANABLER_URL`). The app never changes account details itself.
  Uri get zanablerUrl => _zanablerUrl ?? Uri.parse(defaultZanablerUrl);

  /// Whether [baseUrl] is a server on this computer or emulator, the only
  /// place plain http is meant for (debug builds, against local servers).
  bool get isLocalServer =>
      baseUrl.host == '127.0.0.1' || baseUrl.host == 'localhost';

  factory ApiConfig.fromEnvironment() {
    const base = String.fromEnvironment(
      'FN_API_BASE_URL',
      defaultValue: defaultBaseUrl,
    );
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
    const retired = [
      if (bool.hasEnvironment('FN_API_AUTH')) 'FN_API_AUTH',
      if (bool.hasEnvironment('FN_API_DEV_TOKEN')) 'FN_API_DEV_TOKEN',
      if (bool.hasEnvironment('FN_API_CLIENT_ID')) 'FN_API_CLIENT_ID',
      if (bool.hasEnvironment('FN_API_CLIENT_SECRET')) 'FN_API_CLIENT_SECRET',
    ];

    const timeout = Duration(seconds: timeoutSeconds);
    return ApiConfig(
      baseUrl: Uri.parse(base.trim()),
      isReleaseBuild: const bool.fromEnvironment('dart.vm.product'),
      requestTimeout: timeout < minimumTimeout ? minimumTimeout : timeout,
      // An unknown value is production, the environment of real invoices;
      // the mistake is reported in debug builds.
      environment:
          ApiEnvironment.parse(environment) ?? ApiEnvironment.production,
      rawEnvironment: environment,
      retiredSettings: retired,
      zanablerUrl: Uri.tryParse(zanabler.trim()),
    );
  }

  /// Configuration mistakes worth showing to a developer (debug builds only).
  List<String> get problems {
    final problems = <String>[];
    if (!baseUrl.hasScheme || baseUrl.host.isEmpty) {
      problems.add('FN_API_BASE_URL is not an absolute URL: "$baseUrl".');
    } else if (baseUrl.scheme != 'https' &&
        !(baseUrl.scheme == 'http' && isLocalServer && !isReleaseBuild)) {
      problems.add(
        'FN_API_BASE_URL should use https (plain http only for a local '
        'server, 127.0.0.1 or localhost, in a debug build).',
      );
    }
    if (!baseUrl.path.replaceFirst(RegExp(r'/+$'), '').endsWith('/scanner')) {
      problems.add(
        'FN_API_BASE_URL should be the FN QR Scanner backend, ending with '
        '/scanner (for example https://fnreaderapi.com/scanner).',
      );
    }
    if (rawEnvironment != null &&
        ApiEnvironment.parse(rawEnvironment) == null) {
      problems.add(
        'FN_API_ENVIRONMENT must be "sandbox" or "production"; using "production".',
      );
    }
    if (zanablerUrl.scheme != 'https' || zanablerUrl.host.isEmpty) {
      problems.add('FN_ZANABLER_URL should be an https address.');
    }
    if (retiredSettings.isNotEmpty) {
      final one = retiredSettings.length == 1;
      problems.add(
        '${retiredSettings.join(', ')} ${one ? 'is' : 'are'} no longer used: '
        'the app signs people in through the FN QR Scanner backend and holds '
        'no API credential. Remove ${one ? 'it' : 'them'} from '
        'config/dev.json.',
      );
    }
    return problems;
  }
}
