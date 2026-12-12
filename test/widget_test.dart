import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fn_invoice_verifier/api/fn_reader_api_client.dart';
import 'package:fn_invoice_verifier/app.dart';
import 'package:fn_invoice_verifier/state/verification_controller.dart';
import 'package:fn_invoice_verifier/ui/formatting.dart';
import 'package:fn_invoice_verifier/ui/strings.dart';
import 'package:fn_invoice_verifier/verification/verification_outcome.dart';
import 'package:fn_invoice_verifier/verification/verification_service.dart';

import 'fixtures.dart';

class _StubVerifier implements InvoiceVerifier {
  _StubVerifier(this.outcome);

  final VerificationOutcome outcome;

  @override
  Future<VerificationOutcome> verifyQr(String qrText) async => outcome;
}

Future<VerificationController> _pumpWith(
  WidgetTester tester,
  VerificationOutcome outcome,
) async {
  final controller = VerificationController(_StubVerifier(outcome));
  await tester.pumpWidget(FnInvoiceVerifierApp(controller: controller));
  return controller;
}

void main() {
  testWidgets('start screen offers Scan Invoice', (tester) async {
    await _pumpWith(
      tester,
      const InvoiceNotVerified(NotVerifiedReason.notInRegistry),
    );
    expect(find.text(S.appName), findsWidgets);
    expect(find.text(S.scanInvoice), findsOneWidget);
  });

  testWidgets('verified result', (tester) async {
    final outcome = VerificationService.interpret(
      const ApiResponse(
        statusCode: 200,
        json: verifiedDocument,
        retryAfter: null,
      ),
    );
    final controller = await _pumpWith(tester, outcome);
    await controller.verify(fakeQr);
    await tester.pumpAndSettle();

    expect(find.text(S.verifiedTitle), findsOneWidget);
    // The result list is lazy: scroll to build what is below the fold.
    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('2200000021/2026'), 200,
        scrollable: list);
    await tester.scrollUntilVisible(find.text(S.scanAnother), 300,
        scrollable: list);
    expect(find.text(S.retry), findsNothing);
  });

  testWidgets('not verified result has no retry', (tester) async {
    final controller = await _pumpWith(
      tester,
      const InvoiceNotVerified(NotVerifiedReason.notInRegistry),
    );
    await controller.verify(fakeQr);
    await tester.pumpAndSettle();

    expect(find.text(S.notVerifiedTitle), findsOneWidget);
    expect(find.text(S.retry), findsNothing);
  });

  testWidgets('unavailable result offers retry', (tester) async {
    final controller = await _pumpWith(
      tester,
      const VerificationUnavailable(diagnostic: 'HTTP 503'),
    );
    await controller.verify(fakeQr);
    await tester.pumpAndSettle();

    expect(find.text(S.unavailableTitle), findsOneWidget);
    expect(find.widgetWithText(FilledButton, S.retry), findsOneWidget);
  });

  test('decimals are regrouped, never converted', () {
    expect(Format.decimal('185041321.10'), '185,041,321.10');
    expect(Format.decimal('-1234'), '-1,234');
    expect(Format.decimal('12'), '12');
    expect(Format.decimal('0.000001'), '0.000001');
    expect(Format.decimal('n/a'), 'n/a');
  });
}
