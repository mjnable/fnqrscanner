import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api/fn_reader_api_client.dart';
import 'invoice_document/invoice_sharer.dart';
import 'app.dart';
import 'auth/scanner_session.dart';
import 'auth/secret_store.dart';
import 'auth/sign_in_platform.dart';
import 'state/sign_in_controller.dart';
import 'config/api_config.dart';
import 'state/verification_controller.dart';
import 'verification/verification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // PDFs shared in an earlier session are no longer needed.
  unawaited(PdfInvoiceSharer.clearSharedFiles());

  final config = ApiConfig.fromEnvironment();

  // The person's own session with the FN QR Scanner backend, after they
  // sign in with Zanabler. Plain http only in debug builds, against a local
  // server.
  const store = SecureSecretStore();
  final session = ScannerSession(
    baseUrl: config.baseUrl,
    store: store,
    timeout: config.requestTimeout,
    allowHttp: !config.isReleaseBuild,
  );
  await session.restore();
  final platform = PhoneSignInPlatform();
  final sessionParts = SessionParts(
    session: session,
    signIn: SignInController(
      session: session,
      platform: platform,
      store: store,
    ),
    platform: platform,
    zanablerUrl: config.zanablerUrl,
  );

  final api = FnReaderApiClient(config: config, tokens: session);
  final controller = VerificationController(
    // Results are labelled by the environment that answered. The account's
    // setting is not read from answers: the credential behind an answer
    // decides its environment, the setting comes from the backend's session
    // answers.
    VerificationService(api),
  );

  runApp(
    FnInvoiceVerifierApp(
      controller: controller,
      configProblems: config.problems,
      session: sessionParts,
    ),
  );
}
