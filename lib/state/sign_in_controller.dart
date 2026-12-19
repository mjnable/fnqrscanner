import 'dart:async';

import 'package:flutter/foundation.dart';

import '../auth/scanner_session.dart';
import '../auth/secret_store.dart';
import '../auth/sign_in_platform.dart';

/// Why the last sign-in attempt did not finish.
enum SignInProblem {
  /// No browser could be opened.
  noBrowser,

  /// The code was refused (too old, used already): start again.
  codeRefused,

  /// Zanabler disabled or closed the account.
  deactivated,

  /// The service could not be reached.
  unavailable,
}

/// The sign-in screen's state.
sealed class SignInState {
  const SignInState();
}

final class SignInIdle extends SignInState {
  const SignInIdle([this.problem]);

  final SignInProblem? problem;
}

/// The browser is open on Zanabler.
final class SignInWaiting extends SignInState {
  const SignInWaiting();
}

/// The app received its code and is trading it for tokens.
final class SignInExchanging extends SignInState {
  const SignInExchanging();
}

/// Runs the sign-in: opens the browser, waits for the verified link, and
/// trades its code with [ScannerSession.exchange].
///
/// A code is accepted only while a sign-in started from this app is pending
/// ([pendingFor]): a link someone else sends cannot sign this app in to
/// their account. The mark survives Android closing the app while the
/// browser is open.
class SignInController extends ChangeNotifier {
  SignInController({
    required ScannerSession session,
    required SignInPlatform platform,
    required SecretStore store,
    DateTime Function()? now,
  })  : _session = session,
        _platform = platform,
        _store = store,
        _now = now ?? DateTime.now {
    _links = platform.links.listen(_onLink, onError: (_) {});
  }

  /// How long after "Sign in" a code is still accepted.
  static const Duration pendingFor = Duration(minutes: 10);

  static const String pendingKey = 'scanner.sign_in_started';

  final ScannerSession _session;
  final SignInPlatform _platform;
  final SecretStore _store;
  final DateTime Function() _now;
  late final StreamSubscription<Uri> _links;

  SignInState _state = const SignInIdle();
  bool _handlingLink = false;

  SignInState get state => _state;

  /// Opens Zanabler in the system browser (`create`: its sign-up page).
  Future<void> start({bool create = false}) async {
    if (_state is SignInExchanging) return;
    await _store.write(pendingKey, '${_now().millisecondsSinceEpoch}');
    _set(const SignInWaiting());
    final opened = await _platform.openBrowser(
      _session.signInUri(create: create),
    );
    if (!opened) {
      await _clearPending();
      _set(const SignInIdle(SignInProblem.noBrowser));
    }
  }

  /// Back to the sign-in button, for example when the person closed the
  /// browser without signing in.
  void cancel() {
    if (_state is SignInExchanging) return;
    unawaited(_clearPending());
    _set(const SignInIdle());
  }

  Future<void> _onLink(Uri link) async {
    final code = _session.codeFrom(link);
    if (code == null) return; // Not this backend's sign-in link.
    if (_handlingLink || _state is SignInExchanging) return;
    _handlingLink = true;
    try {
      await _exchange(code);
    } finally {
      _handlingLink = false;
    }
  }

  Future<void> _exchange(String code) async {
    final startedAt = await _pendingSince();
    if (startedAt == null) return; // No sign-in started here: not ours.
    await _clearPending();
    final age = _now().difference(startedAt);
    if (age.isNegative || age > pendingFor) return;
    _set(const SignInExchanging());
    await _platform.closeBrowser();
    final result =
        await _session.exchange(code, device: _platform.deviceLabel);
    _set(switch (result) {
      SignInResult.signedIn => const SignInIdle(),
      SignInResult.codeRefused => const SignInIdle(SignInProblem.codeRefused),
      SignInResult.deactivated => const SignInIdle(SignInProblem.deactivated),
      SignInResult.unavailable => const SignInIdle(SignInProblem.unavailable),
    });
  }

  Future<DateTime?> _pendingSince() async {
    try {
      final ms = int.tryParse(await _store.read(pendingKey) ?? '');
      return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
    } on Object {
      return null;
    }
  }

  Future<void> _clearPending() async {
    try {
      await _store.delete(pendingKey);
    } on Object {
      // Nothing to clear.
    }
  }

  void _set(SignInState state) {
    _state = state;
    notifyListeners();
  }

  @override
  void dispose() {
    _links.cancel();
    super.dispose();
  }
}
