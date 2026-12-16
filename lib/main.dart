import 'package:material_ui/material_ui.dart';

import 'api/fn_reader_api_client.dart';
import 'app.dart';
import 'auth/token_provider.dart';
import 'config/api_config.dart';
import 'state/verification_controller.dart';
import 'verification/verification_service.dart';

void main() {
  final config = ApiConfig.fromEnvironment();
  final TokenProvider tokens = switch (config.authMode) {
    AuthMode.devToken => StaticTokenProvider(config.devAccessToken),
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
