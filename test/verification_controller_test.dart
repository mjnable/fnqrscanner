import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fn_invoice_verifier/state/verification_controller.dart';
import 'package:fn_invoice_verifier/verification/verification_outcome.dart';
import 'package:fn_invoice_verifier/verification/verification_service.dart';

import 'fixtures.dart';

class _FakeVerifier implements InvoiceVerifier {
  final calls = <String>[];
  final pending = <Completer<VerificationOutcome>>[];

  @override
  Future<VerificationOutcome> verifyQr(String qrText) {
    calls.add(qrText);
    final completer = Completer<VerificationOutcome>();
    pending.add(completer);
    return completer.future;
  }
}

void main() {
  test('a second verify while one is in progress is ignored', () async {
    final verifier = _FakeVerifier();
    final controller = VerificationController(verifier);

    final first = controller.verify(fakeQr);
    unawaited(controller.verify(fakeQr));
    expect(controller.isBusy, isTrue);
    expect(verifier.calls, hasLength(1));

    verifier.pending.single.complete(
      const InvoiceNotVerified(NotVerifiedReason.notInRegistry),
    );
    await first;
    expect(controller.state, isA<VerificationCompleted>());
    expect(controller.canRetry, isFalse);
  });

  test('retry waits for Retry-After, then resends the same QR text', () async {
    var now = DateTime(2026, 12, 8, 12);
    final verifier = _FakeVerifier();
    final controller = VerificationController(verifier, clock: () => now);

    final first = controller.verify(fakeQr);
    verifier.pending.last.complete(
      const VerificationUnavailable(
        retryAfter: Duration(seconds: 30),
        diagnostic: 'HTTP 503',
      ),
    );
    await first;

    expect(controller.canRetry, isTrue);
    expect(controller.retryWait, const Duration(seconds: 30));

    await controller.retry(); // Too early: ignored.
    expect(verifier.calls, hasLength(1));

    now = now.add(const Duration(seconds: 30));
    expect(controller.retryWait, Duration.zero);
    final retried = controller.retry();
    expect(verifier.calls, [fakeQr, fakeQr]);
    verifier.pending.last.complete(
      const InvoiceNotVerified(NotVerifiedReason.notInRegistry),
    );
    await retried;
  });

  test('an authentication failure cannot be retried', () async {
    final verifier = _FakeVerifier();
    final controller = VerificationController(verifier);
    final done = controller.verify(fakeQr);
    verifier.pending.last.complete(
      const VerificationFailed(
        TechnicalProblem.authentication,
        diagnostic: 'HTTP 401',
      ),
    );
    await done;
    expect(controller.canRetry, isFalse);
  });

  test('reset goes back to idle', () async {
    final verifier = _FakeVerifier();
    final controller = VerificationController(verifier);
    final done = controller.verify(fakeQr);
    verifier.pending.last.complete(
      const VerificationFailed(TechnicalProblem.timeout, diagnostic: 'x'),
    );
    await done;
    controller.reset();
    expect(controller.state, isA<VerificationIdle>());
    expect(controller.canRetry, isFalse);
  });
}
