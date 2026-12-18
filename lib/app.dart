import 'package:material_ui/material_ui.dart';

import 'config/api_config.dart';
import 'invoice_document/invoice_sharer.dart';
import 'state/verification_controller.dart';
import 'ui/home_screen.dart';
import 'ui/strings.dart';

/// The brand colour: a deep blue.
const Color brandColor = Color(0xFF0B4F9C);

class FnInvoiceVerifierApp extends StatelessWidget {
  const FnInvoiceVerifierApp({
    super.key,
    required this.controller,
    this.sharer = const PdfInvoiceSharer(),
    this.configProblems = const [],
    this.environment = ApiEnvironment.production,
  });

  final VerificationController controller;

  /// Shares a verified invoice as a PDF (replaced in tests).
  final InvoiceSharer sharer;
  final List<String> configProblems;
  final ApiEnvironment environment;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: S.appName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: brandColor,
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: brandColor,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      home: HomeScreen(
        controller: controller,
        sharer: sharer,
        configProblems: configProblems,
        environment: environment,
      ),
    );
  }
}
