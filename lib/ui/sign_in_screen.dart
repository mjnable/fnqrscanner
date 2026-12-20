import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../auth/scanner_session.dart';
import '../state/sign_in_controller.dart';
import 'strings.dart';
import 'zanabler_logo.dart';

/// Shown while nobody is signed in: "Sign in with Zanabler" opens the system
/// browser; the app comes back through its verified link.
class SignInScreen extends StatelessWidget {
  const SignInScreen({
    super.key,
    required this.controller,
    this.signedOutReason = SignedOutReason.none,
  });

  final SignInController controller;

  /// Why the person is signed out, said once above the button.
  final SignedOutReason signedOutReason;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text(S.appName)),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final state = controller.state;
            final message = switch (state) {
              SignInIdle(problem: final problem?) => _problemText(problem),
              SignInIdle() => _reasonText(signedOutReason),
              _ => null,
            };
            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const SizedBox(height: 32),
                Icon(Icons.verified_user,
                    size: 96, color: theme.colorScheme.primary),
                const SizedBox(height: 24),
                Text(
                  S.signInTitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                Text(
                  S.signInBody,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge,
                ),
                if (message != null) ...[
                  const SizedBox(height: 24),
                  Semantics(
                    liveRegion: true,
                    child: Card(
                      color: theme.colorScheme.secondaryContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          message,
                          style: TextStyle(
                              color: theme.colorScheme.onSecondaryContainer),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 32),
                ...switch (state) {
                  SignInIdle() => [
                      FilledButton.icon(
                        onPressed: () => unawaited(controller.start()),
                        icon: const _ZanablerBadge(),
                        label: const Text(S.signIn),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(64),
                          textStyle: theme.textTheme.titleLarge,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () =>
                            unawaited(controller.start(create: true)),
                        style: TextButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                        child: const Text(S.createAccount),
                      ),
                    ],
                  SignInWaiting() => [
                      const _Progress(text: S.signInWaiting),
                      const SizedBox(height: 24),
                      OutlinedButton.icon(
                        onPressed: controller.cancel,
                        icon: const Icon(Icons.close),
                        label: const Text(S.cancel),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                        ),
                      ),
                    ],
                  SignInExchanging() => [
                      const _Progress(text: S.signInExchanging),
                    ],
                },
              ],
            );
          },
        ),
      ),
    );
  }

  static String _problemText(SignInProblem problem) => switch (problem) {
        SignInProblem.noBrowser => S.signInNoBrowser,
        SignInProblem.codeRefused => S.signInCodeRefused,
        SignInProblem.deactivated => S.signInDeactivated,
        SignInProblem.unavailable => S.signInUnavailable,
      };

  static String? _reasonText(SignedOutReason reason) => switch (reason) {
        SignedOutReason.ended => S.signedOutEnded,
        SignedOutReason.deactivated => S.signInDeactivated,
        SignedOutReason.deleted => S.signedOutDeleted,
        SignedOutReason.none || SignedOutReason.signedOut => null,
      };
}

/// The Zanabler mark on a white badge, so its light blues stay visible on the
/// button's colour.
class _ZanablerBadge extends StatelessWidget {
  const _ZanablerBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: const ZanablerLogo(height: 24),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SizedBox(
          width: 48,
          height: 48,
          child: CircularProgressIndicator(strokeWidth: 5),
        ),
        const SizedBox(height: 16),
        Text(
          text,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ],
    );
  }
}
