import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fn_qr_scanner/api/fn_reader_api_client.dart';
import 'support/fake_tokens.dart';
import 'package:fn_qr_scanner/config/api_config.dart';
import 'package:fn_qr_scanner/invoice_document/invoice_sharer.dart';
import 'package:fn_qr_scanner/invoice_document/receipt.dart';
import 'package:fn_qr_scanner/models/api_documents.dart';
import 'package:fn_qr_scanner/state/verification_controller.dart';
import 'package:fn_qr_scanner/ui/result_view.dart';
import 'package:fn_qr_scanner/ui/strings.dart';
import 'package:fn_qr_scanner/verification/verification_outcome.dart';
import 'package:fn_qr_scanner/verification/verification_service.dart';

ApiResponse _quota(Object? meta) => ApiResponse(
      statusCode: 429,
      json: {
        'errors': [
          {
            'status': '429',
            'code': 'quota-exceeded',
            'title': 'Too Many Requests',
            if (meta != null) 'meta': meta,
          },
        ],
      },
      retryAfter: const Duration(days: 3),
    );

TechnicalProblem? _problem(VerificationOutcome outcome) =>
    outcome is VerificationFailed ? outcome.problem : null;

class _NoSharer implements InvoiceSharer {
  @override
  Future<void> share(InvoiceReceipt receipt, {Rect? origin}) async {}
}

class _Never implements InvoiceVerifier {
  @override
  Future<VerificationOutcome> verifyQr(String qrText) =>
      throw UnimplementedError();
}

void main() {
  group('the monthly limit of a signed-in build', () {
    test('the person\'s own limit, or the service\'s', () {
      expect(_problem(VerificationService.interpret(_quota({'scope': 'user'}))),
          TechnicalProblem.userLimitReached);
      expect(
          _problem(VerificationService.interpret(_quota({'scope': 'service'}))),
          TechnicalProblem.serviceFull);
    });

    test('no scope, or an unknown one, is the API\'s own allowance', () {
      for (final meta in [
        null,
        'user',
        {'scope': 'admin'},
        {'scope': 1},
        {'scope': 'USER'},
      ]) {
        expect(_problem(VerificationService.interpret(_quota(meta))),
            TechnicalProblem.quotaExceeded,
            reason: '$meta');
      }
    });

    test('retrying cannot help, so the app does not offer it', () {
      final outcome = VerificationService.interpret(_quota({'scope': 'user'}));
      expect(outcome.isRetryable, isFalse);
      expect(
          VerificationService.interpret(_quota({'scope': 'service'}))
              .isRetryable,
          isFalse);
    });

    test('the date limits start again', () {
      expect(S.nextMonthStart(DateTime.utc(2026, 12, 19)), '1 January 2027');
      expect(S.nextMonthStart(DateTime.utc(2027, 1, 31, 23, 59)),
          '1 February 2027');
      // Counted in UTC: 1 a.m. on 1 March in Kinshasa (UTC+1) is still
      // February in UTC.
      expect(S.nextMonthStart(DateTime.parse('2027-03-01T00:30:00+01:00')),
          '1 March 2027');
    });
  });

  group('the request', () {
    test('the QR text goes in qr=, to the backend', () {
      final client = FnReaderApiClient(
        config: ApiConfig(
          baseUrl: Uri.parse('https://fnreaderapi.com/scanner/'),
          requestTimeout: const Duration(seconds: 75),
        ),
        tokens: const NoAuthTokenProvider(),
      );
      expect(client.scanInvoiceUri('a&filter[nid]=1 é').toString(),
          'https://fnreaderapi.com/scanner/api/invoices?qr=a%26filter%5Bnid%5D%3D1%20%C3%A9');
    });
  });

  group('configuration', () {
    ApiConfig config(String base, {String zanabler = 'https://zanabler.com'}) =>
        ApiConfig(
          baseUrl: Uri.parse(base),
          requestTimeout: const Duration(seconds: 75),
          zanablerUrl: Uri.parse(zanabler),
        );

    test('the backend address must end with /scanner', () {
      expect(config('https://fnreaderapi.com/scanner').problems, isEmpty);
      expect(config('https://fnreaderapi.com/scanner/').problems, isEmpty);
      expect(config('https://fnreaderapi.com').problems.single,
          contains('/scanner'));
    });

    test('plain http only for a local server, in a debug build', () {
      expect(config('http://127.0.0.1:8001/scanner').problems, isEmpty);
      expect(config('http://localhost:8001/scanner').problems, isEmpty);
      expect(config('http://fnreaderapi.com/scanner').problems.single,
          contains('https'));
      expect(
          ApiConfig(
            baseUrl: Uri.parse('http://127.0.0.1:8001/scanner'),
            requestTimeout: const Duration(seconds: 75),
            isReleaseBuild: true,
          ).problems.single,
          contains('https'));
    });

    test('the old credential settings are reported as unused', () {
      final problems = ApiConfig(
        baseUrl: Uri.parse('https://fnreaderapi.com/scanner'),
        requestTimeout: const Duration(seconds: 75),
        retiredSettings: const ['FN_API_CLIENT_ID', 'FN_API_CLIENT_SECRET'],
      ).problems;
      expect(
          problems.single,
          contains(
              'FN_API_CLIENT_ID, FN_API_CLIENT_SECRET are no longer used'));
    });

    test('the default backend is the live FN QR Scanner backend', () {
      expect(ApiConfig.defaultBaseUrl, 'https://fnreaderapi.com/scanner');
      final built = ApiConfig.fromEnvironment();
      expect(built.retiredSettings, isEmpty);
    });

    test('Zanabler must be https', () {
      expect(
          config('https://fnreaderapi.com/scanner',
                  zanabler: 'http://zanabler.com')
              .problems
              .single,
          contains('FN_ZANABLER_URL'));
    });

    test('Zanabler defaults to zanabler.com', () {
      expect(
          ApiConfig(
            baseUrl: Uri.parse('https://fnreaderapi.com/scanner'),
            requestTimeout: const Duration(seconds: 75),
          ).zanablerUrl.toString(),
          'https://zanabler.com');
    });
  });

  group('the result screen', () {
    Future<void> pump(WidgetTester tester, VerificationOutcome outcome,
        {bool personal = true}) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ResultView(
            outcome: outcome,
            controller: VerificationController(_Never()),
            onScanAnother: () {},
            sharer: _NoSharer(),
            personalUsage: personal,
            now: () => DateTime.utc(2026, 12, 19),
          ),
        ),
      ));
    }

    testWidgets('my monthly limit, with the date it starts again',
        (tester) async {
      await pump(
          tester,
          const VerificationFailed(TechnicalProblem.userLimitReached,
              diagnostic: ''));
      expect(find.text(S.userLimitTitle), findsOneWidget);
      expect(find.text(S.userLimitBody('1 January 2027')), findsOneWidget);
      expect(find.text(S.retry), findsNothing);
    });

    testWidgets('the service is full this month', (tester) async {
      await pump(
          tester,
          const VerificationFailed(TechnicalProblem.serviceFull,
              diagnostic: ''));
      expect(find.text(S.serviceFullTitle), findsOneWidget);
      expect(find.text(S.serviceFullBody('1 January 2027')), findsOneWidget);
    });

    testWidgets('my requests this month', (tester) async {
      await pump(
          tester,
          const InvoiceNotVerified(NotVerifiedReason.notInRegistry,
              usage: ApiUsage(used: 3, included: 20, remaining: 17)));
      expect(find.text('Your requests this month: 3 of 20 (17 left)'),
          findsOneWidget);
    });

    testWidgets('no usage line in other production builds', (tester) async {
      await pump(
          tester,
          const InvoiceNotVerified(NotVerifiedReason.notInRegistry,
              usage: ApiUsage(used: 3, included: 20, remaining: 17)),
          personal: false);
      expect(find.textContaining('requests this month'), findsNothing);
    });
  });
}
