import 'dart:async';

import 'package:barcode_widget/barcode_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fn_qr_scanner/api/fn_reader_api_client.dart';
import 'package:fn_qr_scanner/app.dart';
import 'package:fn_qr_scanner/config/api_config.dart';
import 'package:fn_qr_scanner/invoice_document/invoice_sharer.dart';
import 'package:fn_qr_scanner/invoice_document/receipt.dart';
import 'package:fn_qr_scanner/models/api_documents.dart';
import 'package:fn_qr_scanner/models/invoice.dart';
import 'package:fn_qr_scanner/state/verification_controller.dart';
import 'package:fn_qr_scanner/ui/formatting.dart';
import 'package:fn_qr_scanner/ui/strings.dart';
import 'package:fn_qr_scanner/verification/verification_outcome.dart';
import 'package:fn_qr_scanner/verification/verification_service.dart';

import 'fixtures.dart';

class _StubVerifier implements InvoiceVerifier {
  _StubVerifier(this.outcome);

  final VerificationOutcome outcome;

  @override
  Future<VerificationOutcome> verifyQr(String qrText) async => outcome;
}

/// Never answers until [answer] completes.
class _SlowVerifier implements InvoiceVerifier {
  final answer = Completer<VerificationOutcome>();

  @override
  Future<VerificationOutcome> verifyQr(String qrText) => answer.future;
}

class _FakeSharer implements InvoiceSharer {
  _FakeSharer({this.fail = false});

  final bool fail;
  final shared = <InvoiceReceipt>[];

  @override
  Future<void> share(InvoiceReceipt receipt, {Rect? origin}) async {
    if (fail) throw StateError('no share target');
    shared.add(receipt);
  }
}

Future<VerificationController> _pumpWith(
  WidgetTester tester,
  VerificationOutcome outcome, {
  ApiEnvironment environment = ApiEnvironment.production,
  InvoiceSharer? sharer,
}) async {
  final controller = VerificationController(_StubVerifier(outcome));
  await tester.pumpWidget(
    FnInvoiceVerifierApp(
      controller: controller,
      environment: environment,
      sharer: sharer ?? _FakeSharer(),
    ),
  );
  return controller;
}

VerificationOutcome _verified() => VerificationService.interpret(
      const ApiResponse(
        statusCode: 200,
        json: verifiedDocument,
        retryAfter: null,
      ),
    );

/// Scrolls the result list until [finder] is built and visible.
Future<void> _scrollTo(WidgetTester tester, Finder finder) => tester
    .scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);

void main() {
  testWidgets('start screen offers Scan Invoice', (tester) async {
    await _pumpWith(
      tester,
      const InvoiceNotVerified(NotVerifiedReason.notInRegistry),
    );
    expect(find.text(S.appName), findsWidgets);
    expect(find.text(S.scanInvoice), findsOneWidget);
  });

  testWidgets('verified result: the check, the header and the actions',
      (tester) async {
    final controller = await _pumpWith(tester, _verified());
    await controller.verify(fakeQr);
    await tester.pumpAndSettle();

    expect(find.text(S.verifiedTitle), findsOneWidget);
    // The result list is lazy: scroll to build what is below the fold.
    await _scrollTo(tester, find.text('FACTURE DE VENTE · 2200000021/2026'));
    expect(find.text('FAKE SELLER SARL'), findsOneWidget);
    expect(find.text('FAKE CLIENT SA'), findsOneWidget);
    expect(find.text('30/11/2026 15:08:11'), findsOneWidget);
    expect(find.text('2.320,00 CDF'), findsOneWidget);
    await _scrollTo(tester, find.text(S.scanAnother));
    expect(find.text(S.viewInvoice), findsOneWidget);
    expect(find.text(S.sharePdf), findsOneWidget);
    expect(find.text(S.retry), findsNothing);
  });

  testWidgets('View invoice shows the DGI receipt', (tester) async {
    final controller = await _pumpWith(tester, _verified());
    await controller.verify(fakeQr);
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.text(S.viewInvoice));
    await tester.tap(find.text(S.viewInvoice));
    await tester.pumpAndSettle();

    expect(find.text(S.invoiceTitle), findsOneWidget);
    expect(find.text('No : 2200000021/2026'), findsOneWidget);
    expect(find.text(ReceiptLabels.copyTitle), findsWidgets);
    final receipt = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('CODE DEF/DGI'), 300,
        scrollable: receipt);
    await tester.scrollUntilVisible(find.byType(BarcodeWidget), 300,
        scrollable: receipt);
    expect(find.text(S.sharePdf), findsOneWidget);
  });

  testWidgets('Share PDF hands the invoice to the sharer', (tester) async {
    final sharer = _FakeSharer();
    final controller = await _pumpWith(tester, _verified(), sharer: sharer);
    await controller.verify(fakeQr);
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.text(S.sharePdf));
    await tester.tap(find.text(S.sharePdf));
    await tester.pumpAndSettle();

    expect(sharer.shared, hasLength(1));
    expect(sharer.shared.single.fileName, 'facture-2200000021-2026.pdf');
    expect(find.text(S.shareFailed), findsNothing);
  });

  testWidgets('a failed share says so', (tester) async {
    final controller =
        await _pumpWith(tester, _verified(), sharer: _FakeSharer(fail: true));
    await controller.verify(fakeQr);
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.text(S.sharePdf));
    await tester.tap(find.text(S.sharePdf));
    await tester.pump();
    expect(find.text(S.shareFailed), findsOneWidget);
  });

  testWidgets('an invoice found without details offers no view nor share',
      (tester) async {
    final found = InvoiceVerified(Invoice.fromJson(const {
      'type': 'invoices',
      'id': 'FAKE-CODE-0000-1111-2222-3333',
      'attributes': {'status': 'found'},
    }));
    final controller = await _pumpWith(tester, found);
    await controller.verify(fakeQr);
    await tester.pumpAndSettle();

    expect(find.text(S.verifiedTitle), findsOneWidget);
    await _scrollTo(tester, find.text(S.scanAnother));
    expect(find.text(S.viewInvoice), findsNothing);
    expect(find.text(S.sharePdf), findsNothing);
  });

  testWidgets('Cancel stops waiting for the registry', (tester) async {
    final verifier = _SlowVerifier();
    final controller = VerificationController(verifier);
    await tester.pumpWidget(
      FnInvoiceVerifierApp(controller: controller, sharer: _FakeSharer()),
    );
    unawaited(controller.verify(fakeQr));
    await tester.pump();
    expect(find.text(S.verifying), findsOneWidget);

    await tester.tap(find.text(S.cancel));
    await tester.pumpAndSettle();
    expect(find.text(S.scanInvoice), findsOneWidget);

    // The late answer changes nothing.
    verifier.answer.complete(_verified());
    await tester.pumpAndSettle();
    expect(find.text(S.scanInvoice), findsOneWidget);
    expect(find.text(S.verifiedTitle), findsNothing);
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

  testWidgets('a sandbox build says so on every screen', (tester) async {
    final controller = await _pumpWith(
      tester,
      const InvoiceNotVerified(
        NotVerifiedReason.notInRegistry,
        usage: ApiUsage(used: 120, included: 500, remaining: 380),
      ),
      environment: ApiEnvironment.sandbox,
    );
    expect(find.text(S.sandboxBadge), findsOneWidget);
    expect(find.text(S.sandboxNotice), findsOneWidget);

    await controller.verify(fakeQr);
    await tester.pumpAndSettle();
    expect(find.text(S.notVerifiedTitle), findsOneWidget);
    expect(find.text(S.sandboxBadge), findsOneWidget);
    expect(find.text(S.sandboxNotice), findsOneWidget);
    expect(find.text('Sandbox requests this month: 120 of 500 (380 left)'),
        findsOneWidget);
  });

  testWidgets('a production build shows no sandbox mark nor usage',
      (tester) async {
    final controller = await _pumpWith(
      tester,
      const InvoiceNotVerified(
        NotVerifiedReason.notInRegistry,
        usage: ApiUsage(used: 7),
      ),
    );
    expect(find.text(S.sandboxBadge), findsNothing);
    expect(find.text(S.sandboxNotice), findsNothing);
    await controller.verify(fakeQr);
    await tester.pumpAndSettle();
    expect(find.text(S.sandboxNotice), findsNothing);
    expect(find.textContaining('requests this month'), findsNothing);
  });

  testWidgets('an answer from another environment shows no result',
      (tester) async {
    final controller = await _pumpWith(
      tester,
      const VerificationFailed(
        TechnicalProblem.environmentMismatch,
        diagnostic: 'HTTP 200',
      ),
    );
    await controller.verify(fakeQr);
    await tester.pumpAndSettle();
    expect(find.text(S.environmentMismatchTitle), findsOneWidget);
    expect(find.text(S.verifiedTitle), findsNothing);
    expect(find.text(S.retry), findsNothing);
  });

  testWidgets('used-up test requests: said so, no retry', (tester) async {
    final controller = await _pumpWith(
      tester,
      const VerificationFailed(
        TechnicalProblem.quotaExceeded,
        retryAfter: Duration(days: 2),
        diagnostic: 'HTTP 429 [quota-exceeded]',
      ),
      environment: ApiEnvironment.sandbox,
    );
    await controller.verify(fakeQr);
    await tester.pumpAndSettle();
    expect(find.text(S.quotaExceededTitle), findsOneWidget);
    expect(find.textContaining(S.retry), findsNothing);
  });

  testWidgets('an unavailable environment says nothing about the invoice',
      (tester) async {
    final controller = await _pumpWith(
      tester,
      const VerificationUnavailable(
        diagnostic: 'HTTP 503 [environment-unavailable]',
        environmentUnavailable: true,
      ),
    );
    await controller.verify(fakeQr);
    await tester.pumpAndSettle();
    expect(find.text(S.unavailableTitle), findsOneWidget);
    expect(find.text(S.environmentUnavailableBody), findsOneWidget);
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
