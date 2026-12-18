import 'package:flutter/foundation.dart';

import '../verification/verification_outcome.dart';
import '../verification/verification_service.dart';

sealed class VerificationState {
  const VerificationState();
}

/// Nothing scanned yet (or the user started over).
final class VerificationIdle extends VerificationState {
  const VerificationIdle();
}

/// A check is in progress.
final class VerificationInProgress extends VerificationState {
  const VerificationInProgress();
}

/// A check finished.
final class VerificationCompleted extends VerificationState {
  const VerificationCompleted(this.outcome);

  final VerificationOutcome outcome;
}

/// Runs one verification at a time and remembers the last QR code (in
/// memory only) so that a technical failure can be retried.
class VerificationController extends ChangeNotifier {
  VerificationController(this._verifier, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final InvoiceVerifier _verifier;
  final DateTime Function() _clock;

  VerificationState _state = const VerificationIdle();
  String? _lastQr;
  DateTime? _retryNotBefore;
  bool _disposed = false;

  /// Counts checks started; a check whose answer arrives after [cancel] (or
  /// after a newer check started) finds a different value and is dropped.
  int _generation = 0;

  VerificationState get state => _state;

  bool get isBusy => _state is VerificationInProgress;

  /// Verifies [qrText]. Ignored while another check is in progress, so a
  /// double tap or a second detection cannot send a duplicate request.
  Future<void> verify(String qrText) async {
    if (isBusy) return;
    final generation = ++_generation;
    _lastQr = qrText;
    _retryNotBefore = null;
    _setState(const VerificationInProgress());

    VerificationOutcome outcome;
    try {
      outcome = await _verifier.verifyQr(qrText);
    } catch (e) {
      outcome = VerificationFailed(
        TechnicalProblem.unexpected,
        diagnostic: e.runtimeType.toString(),
      );
    }
    if (_disposed || generation != _generation) return; // Cancelled.

    final wait = outcome.retryAfter;
    _retryNotBefore = wait == null ? null : _clock().add(wait);
    _setState(VerificationCompleted(outcome));
  }

  /// Whether the last result was a technical failure worth retrying.
  bool get canRetry {
    final state = _state;
    return state is VerificationCompleted &&
        state.outcome.isRetryable &&
        _lastQr != null;
  }

  /// How long the API asked us to wait before retrying; zero when we may.
  Duration get retryWait {
    final notBefore = _retryNotBefore;
    if (notBefore == null) return Duration.zero;
    final wait = notBefore.difference(_clock());
    return wait.isNegative ? Duration.zero : wait;
  }

  /// Sends the last QR code again, unless the API's Retry-After has not
  /// elapsed yet.
  Future<void> retry() async {
    final qr = _lastQr;
    if (!canRetry || qr == null || retryWait > Duration.zero) return;
    await verify(qr);
  }

  /// Stops waiting for the check in progress and goes back to the start
  /// screen. Its answer, if it still comes, is ignored. The request itself
  /// may still reach the API.
  void cancel() {
    if (!isBusy) return;
    _generation++;
    _lastQr = null;
    _retryNotBefore = null;
    _setState(const VerificationIdle());
  }

  /// Back to the start screen; forgets the last QR code.
  void reset() {
    if (isBusy) return;
    _lastQr = null;
    _retryNotBefore = null;
    _setState(const VerificationIdle());
  }

  void _setState(VerificationState state) {
    _state = state;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
