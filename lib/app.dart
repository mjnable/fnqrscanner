import 'package:material_ui/material_ui.dart';

import 'auth/scanner_session.dart';
import 'auth/sign_in_platform.dart';
import 'config/api_config.dart';
import 'invoice_document/invoice_sharer.dart';
import 'state/sign_in_controller.dart';
import 'state/verification_controller.dart';
import 'ui/account_screen.dart';
import 'ui/home_screen.dart';
import 'ui/sign_in_screen.dart';
import 'ui/strings.dart';

/// The brand colour: a deep blue.
const Color brandColor = Color(0xFF0B4F9C);

/// What signing in needs: the session, the sign-in flow and the phone.
class SessionParts {
  const SessionParts({
    required this.session,
    required this.signIn,
    required this.platform,
    required this.zanablerUrl,
  });

  final ScannerSession session;
  final SignInController signIn;
  final SignInPlatform platform;
  final Uri zanablerUrl;
}

class FnInvoiceVerifierApp extends StatelessWidget {
  const FnInvoiceVerifierApp({
    super.key,
    required this.controller,
    this.sharer = const PdfInvoiceSharer(),
    this.configProblems = const [],
    this.environment = ApiEnvironment.production,
    this.session,
  });

  final VerificationController controller;

  /// Shares a verified invoice as a PDF (replaced in tests).
  final InvoiceSharer sharer;
  final List<String> configProblems;
  final ApiEnvironment environment;

  /// Set in signed-in builds: the app then starts on the sign-in screen
  /// until someone is signed in.
  final SessionParts? session;

  @override
  Widget build(BuildContext context) {
    final session = this.session;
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
      home: session == null
          ? HomeScreen(
              controller: controller,
              sharer: sharer,
              configProblems: configProblems,
              environment: environment,
            )
          : _SessionGate(
              parts: session,
              controller: controller,
              sharer: sharer,
              configProblems: configProblems,
              environment: environment,
            ),
    );
  }
}

/// The sign-in screen while signed out, the scanner while signed in. When
/// the session ends (sign-out, deletion, refused refresh), every screen on
/// top closes and the last result is forgotten.
class _SessionGate extends StatefulWidget {
  const _SessionGate({
    required this.parts,
    required this.controller,
    required this.sharer,
    required this.configProblems,
    required this.environment,
  });

  final SessionParts parts;
  final VerificationController controller;
  final InvoiceSharer sharer;
  final List<String> configProblems;
  final ApiEnvironment environment;

  @override
  State<_SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<_SessionGate> {
  late bool _signedIn;

  @override
  void initState() {
    super.initState();
    _signedIn = widget.parts.session.state is SignedIn;
    widget.parts.session.addListener(_changed);
  }

  @override
  void dispose() {
    widget.parts.session.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final signedIn = widget.parts.session.state is SignedIn;
    if (signedIn == _signedIn) return;
    if (!signedIn) {
      widget.controller.reset();
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
    setState(() => _signedIn = signedIn);
  }

  void _openAccount() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => AccountScreen(
        session: widget.parts.session,
        platform: widget.parts.platform,
        zanablerUrl: widget.parts.zanablerUrl,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.parts.session.state;
    return switch (state) {
      SignedIn() => HomeScreen(
          controller: widget.controller,
          sharer: widget.sharer,
          configProblems: widget.configProblems,
          environment: widget.environment,
          onOpenAccount: _openAccount,
        ),
      SignedOut(:final reason) => SignInScreen(
          controller: widget.parts.signIn,
          signedOutReason: reason,
        ),
    };
  }
}
