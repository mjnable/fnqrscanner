import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api/fn_reader_api_client.dart';
import 'invoice_document/invoice_sharer.dart';
import 'app.dart';
import 'auth/client_credentials_token_provider.dart';
import 'auth/scanner_session.dart';
import 'auth/secret_store.dart';
import 'auth/sign_in_platform.dart';
import 'auth/token_provider.dart';
import 'state/sign_in_controller.dart';
import 'config/api_config.dart';
import 'state/verification_controller.dart';
import 'verification/verification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // PDFs shared in an earlier session are no longer needed.
  unawaited(PdfInvoiceSharer.clearSharedFiles());

  final config = ApiConfig.fromEnvironment();

  // Signed-in builds: the person's own session with the FN QR Scanner
  // backend. Plain http only in debug builds, against a local server.
  SessionParts? sessionParts;
  if (config.usesSession) {
    const store = SecureSecretStore();
    final session = ScannerSession(
      baseUrl: config.baseUrl,
      store: store,
      timeout: config.requestTimeout,
      allowHttp: !config.isReleaseBuild,
    );
    await session.restore();
    final platform = PhoneSignInPlatform();
    sessionParts = SessionParts(
      session: session,
      signIn: SignInController(
        session: session,
        platform: platform,
        store: store,
      ),
      platform: platform,
      zanablerUrl: config.zanablerUrl,
    );
  }

  final TokenProvider tokens = switch (config.authMode) {
    AuthMode.session => sessionParts!.session,
    AuthMode.devToken => StaticTokenProvider(config.devAccessToken),
    AuthMode.clientCredentials when config.allowsClientCredentials =>
      ClientCredentialsTokenProvider(
        baseUrl: config.baseUrl,
        clientId: config.clientId,
        clientSecret: config.clientSecret,
        timeout: config.requestTimeout,
      ),
    // A release build never uses the client secret (see ApiConfig).
    AuthMode.clientCredentials => const NoAuthTokenProvider(),
    AuthMode.none => const NoAuthTokenProvider(),
  };
  final api = FnReaderApiClient(config: config, tokens: tokens);
  final controller = VerificationController(
    VerificationService(api, environment: config.environment),
  );

  runApp(
    FnInvoiceVerifierApp(
      controller: controller,
      configProblems: config.problems,
      environment: config.environment,
      session: sessionParts,
    ),
  );
}
