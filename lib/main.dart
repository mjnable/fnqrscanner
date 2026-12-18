import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api/fn_reader_api_client.dart';
import 'invoice_document/invoice_sharer.dart';
import 'app.dart';
import 'auth/client_credentials_token_provider.dart';
import 'auth/token_provider.dart';
import 'config/api_config.dart';
import 'state/verification_controller.dart';
import 'verification/verification_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // PDFs shared in an earlier session are no longer needed.
  unawaited(PdfInvoiceSharer.clearSharedFiles());

  final config = ApiConfig.fromEnvironment();
  final TokenProvider tokens = switch (config.authMode) {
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
    ),
  );
}
