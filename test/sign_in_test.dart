import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fn_qr_scanner/app.dart';
import 'package:fn_qr_scanner/auth/scanner_session.dart';
import 'package:fn_qr_scanner/auth/secret_store.dart';
import 'package:fn_qr_scanner/auth/sign_in_platform.dart';
import 'package:fn_qr_scanner/state/sign_in_controller.dart';
import 'package:fn_qr_scanner/state/verification_controller.dart';
import 'package:fn_qr_scanner/ui/strings.dart';
import 'package:fn_qr_scanner/ui/zanabler_logo.dart';
import 'package:fn_qr_scanner/verification/verification_outcome.dart';
import 'package:fn_qr_scanner/verification/verification_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _base = 'https://fnreaderapi.com/scanner';
final _code = 'C' * 43;
final _link = Uri.parse('$_base/app/signed-in?code=$_code');

/// Lets the real asynchronous work (storage, HTTP mock) finish.
Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await pumpEventQueue();
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

class _FakePlatform implements SignInPlatform {
  _FakePlatform({this.opens = true});

  final bool opens;
  final linkStream = StreamController<Uri>.broadcast();
  final opened = <Uri>[];
  final external = <Uri>[];
  int closed = 0;

  @override
  Future<bool> openBrowser(Uri uri) async {
    opened.add(uri);
    return opens;
  }

  @override
  Future<void> closeBrowser() async => closed++;

  @override
  Future<bool> openExternal(Uri uri) async {
    external.add(uri);
    return true;
  }

  @override
  Stream<Uri> get links => linkStream.stream;

  @override
  String get deviceLabel => 'Test phone';
}

class _Backend {
  final requests = <http.Request>[];
  http.Response Function(http.Request) answer = (request) =>
      request.url.path.endsWith('/api/session') && request.method == 'POST'
          ? http.Response(
              jsonEncode({
                'access_token': 'access-1',
                'token_type': 'Bearer',
                'expires_in': 900,
                'refresh_token': 'fqr_${'a' * 43}',
                'user': {'name': 'Ada'},
              }),
              200)
          : http.Response('', 204);

  late final client = MockClient((request) async {
    requests.add(request);
    return answer(request);
  });
}

/// The backend's answers with the account's setting in the tokens, and the
/// setting route answering with what was asked.
http.Response Function(http.Request) _withSetting(Map<String, Object?> user) =>
    (request) {
      if (request.url.path.endsWith('/api/session') &&
          request.method == 'POST') {
        return http.Response(
            jsonEncode({
              'access_token': 'access-1',
              'token_type': 'Bearer',
              'expires_in': 900,
              'refresh_token': 'fqr_${'a' * 43}',
              'user': {'name': 'Ada', ...user},
            }),
            200);
      }
      if (request.method == 'PUT') {
        final asked = (jsonDecode(request.body) as Map)['environment'];
        return http.Response(
            jsonEncode({'environment': asked, 'sandbox_available': true}), 200);
      }
      return http.Response('', 204);
    };

class _Parts {
  _Parts(
      {DateTime Function()? now, bool opens = true, MemorySecretStore? store})
      : store = store ?? MemorySecretStore(),
        platform = _FakePlatform(opens: opens) {
    session = ScannerSession(
      baseUrl: Uri.parse(_base),
      store: this.store,
      timeout: const Duration(seconds: 5),
      httpClient: backend.client,
    );
    controller = SignInController(
      session: session,
      platform: platform,
      store: this.store,
      now: now,
    );
  }

  final MemorySecretStore store;
  final _FakePlatform platform;
  final backend = _Backend();
  late final ScannerSession session;
  late final SignInController controller;

  Future<void> link(Uri uri) async {
    platform.linkStream.add(uri);
    await _settle();
  }
}

class _StubVerifier implements InvoiceVerifier {
  @override
  Future<VerificationOutcome> verifyQr(String qrText) async =>
      const VerificationFailed(TechnicalProblem.userLimitReached,
          diagnostic: 'HTTP 429');
}

void main() {
  group('the sign-in link is accepted only after "Sign in" here', () {
    test('sign in, receive the link, trade the code', () async {
      final parts = _Parts();
      await parts.controller.start();
      expect(parts.platform.opened.single.toString(), '$_base/auth/start');
      expect(parts.controller.state, isA<SignInWaiting>());

      await parts.link(_link);
      expect(parts.platform.closed, 1);
      expect(parts.session.state, isA<SignedIn>());
      expect(parts.controller.state, isA<SignInIdle>());
      expect(jsonDecode(parts.backend.requests.single.body),
          {'code': _code, 'device': 'Test phone'});
    });

    test(
        "a link nobody asked for is ignored: no sign-in into someone else's "
        'account', () async {
      final parts = _Parts();
      await parts.link(_link);
      expect(parts.backend.requests, isEmpty);
      expect(parts.session.state, isA<SignedOut>());
    });

    test('a link is used once: a replay is ignored', () async {
      final parts = _Parts();
      await parts.controller.start();
      await parts.link(_link);
      await parts.session.signOut();
      final before = parts.backend.requests.length;
      await parts.link(_link);
      expect(parts.backend.requests.length, before);
      expect(parts.session.state, isA<SignedOut>());
    });

    test('two links at once start one exchange', () async {
      final parts = _Parts();
      await parts.controller.start();
      parts.platform.linkStream
        ..add(_link)
        ..add(Uri.parse('$_base/app/signed-in?code=${'D' * 43}'));
      await _settle();
      expect(parts.backend.requests, hasLength(1));
    });

    test('after ten minutes the link is ignored', () async {
      var now = DateTime(2026, 12, 19, 12);
      final parts = _Parts(now: () => now);
      await parts.controller.start();
      now = now.add(const Duration(minutes: 10, seconds: 1));
      await parts.link(_link);
      expect(parts.backend.requests, isEmpty);
    });

    test('a clock moved back is not a pending sign-in', () async {
      var now = DateTime(2026, 12, 19, 12);
      final parts = _Parts(now: () => now);
      await parts.controller.start();
      now = now.subtract(const Duration(hours: 1));
      await parts.link(_link);
      expect(parts.backend.requests, isEmpty);
    });

    test("another site's link is ignored and keeps the sign-in pending",
        () async {
      final parts = _Parts();
      await parts.controller.start();
      await parts.link(
          Uri.parse('https://evil.test/scanner/app/signed-in?code=$_code'));
      expect(parts.backend.requests, isEmpty);
      await parts.link(_link);
      expect(parts.session.state, isA<SignedIn>());
    });

    test('the pending sign-in survives Android closing the app', () async {
      final store = MemorySecretStore();
      final first = _Parts(store: store);
      await first.controller.start();
      first.controller.dispose();

      final restarted = _Parts(store: store);
      await restarted.link(_link);
      expect(restarted.session.state, isA<SignedIn>());
    });

    test('cancel forgets the pending sign-in', () async {
      final parts = _Parts();
      await parts.controller.start();
      parts.controller.cancel();
      await _settle();
      await parts.link(_link);
      expect(parts.backend.requests, isEmpty);
    });

    test('no browser', () async {
      final parts = _Parts(opens: false);
      await parts.controller.start();
      expect((parts.controller.state as SignInIdle).problem,
          SignInProblem.noBrowser);
      expect(parts.store.values, isEmpty);
    });

    test('a refused code says to sign in again', () async {
      final parts = _Parts();
      parts.backend.answer =
          (_) => http.Response(jsonEncode({'error': 'invalid_grant'}), 400);
      await parts.controller.start();
      await parts.link(_link);
      expect((parts.controller.state as SignInIdle).problem,
          SignInProblem.codeRefused);
      expect(parts.session.state, isA<SignedOut>());
    });
  });

  group('screens', () {
    Future<_Parts> pumpApp(WidgetTester tester,
        {bool signedIn = false, Map<String, Object?>? user}) async {
      final parts = _Parts();
      if (user != null) parts.backend.answer = _withSetting(user);
      if (signedIn) {
        await tester.runAsync(() async {
          await parts.controller.start();
          await parts.link(_link);
        });
      }
      await tester.pumpWidget(FnInvoiceVerifierApp(
        controller: VerificationController(_StubVerifier()),
        session: SessionParts(
          session: parts.session,
          signIn: parts.controller,
          platform: parts.platform,
          zanablerUrl: Uri.parse('https://zanabler.com'),
        ),
      ));
      await tester.pump();
      return parts;
    }

    Future<void> tapAndWait(WidgetTester tester, Finder finder) async {
      await tester.runAsync(() async {
        await tester.tap(finder);
        await _settle();
      });
      await tester.pumpAndSettle();
    }

    testWidgets('signed out: the sign-in screen, nothing else', (tester) async {
      final parts = await pumpApp(tester);
      expect(find.text(S.signIn), findsOneWidget);
      expect(find.text(S.scanInvoice), findsNothing);
      expect(
        find.descendant(
          of: find.widgetWithText(FilledButton, S.signIn),
          matching: find.byType(ZanablerLogo),
        ),
        findsOneWidget,
      );

      await tester.runAsync(() async {
        await tester.tap(find.text(S.createAccount));
        await _settle();
      });
      await tester.pump();
      expect(parts.platform.opened.single.queryParameters['create'], '1');
      expect(find.text(S.signInWaiting), findsOneWidget);
    });

    testWidgets('signing in opens the scanner, with the account button',
        (tester) async {
      final parts = await pumpApp(tester);
      await tester.runAsync(() async {
        await tester.tap(find.text(S.signIn));
        await _settle();
        await parts.link(_link);
      });
      await tester.pumpAndSettle();
      expect(find.text(S.scanInvoice), findsOneWidget);
      expect(find.byTooltip(S.account), findsOneWidget);
    });

    testWidgets('the account screen names the person and links to Zanabler',
        (tester) async {
      final parts = await pumpApp(tester, signedIn: true);
      await tester.tap(find.byTooltip(S.account));
      await tester.pumpAndSettle();
      expect(find.text(S.signedInAs('Ada')), findsOneWidget);
      await tapAndWait(tester, find.text(S.manageAccount));
      expect(parts.platform.external.single.toString(),
          'https://zanabler.com/en/account');
    });

    testWidgets('"Delete my data" asks first; cancelling deletes nothing',
        (tester) async {
      final parts = await pumpApp(tester, signedIn: true);
      await tester.tap(find.byTooltip(S.account));
      await tester.pumpAndSettle();
      await tester.tap(find.text(S.deleteMyData));
      await tester.pumpAndSettle();
      expect(find.text(S.deleteTitle), findsOneWidget);
      await tester.tap(find.text(S.cancel));
      await tester.pumpAndSettle();
      expect(
          parts.backend.requests.where((r) => r.method == 'DELETE'), isEmpty);
      expect(parts.session.state, isA<SignedIn>());
    });

    testWidgets('deleting my data returns to sign-in, saying what happened',
        (tester) async {
      final parts = await pumpApp(tester, signedIn: true);
      await tester.tap(find.byTooltip(S.account));
      await tester.pumpAndSettle();
      await tester.tap(find.text(S.deleteMyData));
      await tester.pumpAndSettle();
      await tapAndWait(
          tester, find.widgetWithText(FilledButton, S.deleteConfirm));
      expect(parts.backend.requests.last.url.path, '/scanner/api/me');
      expect(find.text(S.signedOutDeleted), findsOneWidget);
      expect(find.text(S.signIn), findsOneWidget);
      expect(parts.store.values, isEmpty);
    });

    testWidgets('a failed deletion keeps the person signed in, saying so',
        (tester) async {
      final parts = await pumpApp(tester, signedIn: true);
      parts.backend.answer = (_) => http.Response('', 500);
      await tester.tap(find.byTooltip(S.account));
      await tester.pumpAndSettle();
      await tester.tap(find.text(S.deleteMyData));
      await tester.pumpAndSettle();
      await tapAndWait(
          tester, find.widgetWithText(FilledButton, S.deleteConfirm));
      expect(find.text(S.deleteFailed), findsOneWidget);
      expect(parts.session.state, isA<SignedIn>());
    });

    testWidgets('test checks are asked for first; cancelling sends nothing',
        (tester) async {
      final parts = await pumpApp(tester,
          signedIn: true, user: {'sandbox_available': true});
      await tester.tap(find.byTooltip(S.account));
      await tester.pumpAndSettle();
      expect(find.text(S.testChecksOff), findsOneWidget);
      await tester.tap(find.text(S.testChecksSwitch));
      await tester.pumpAndSettle();
      expect(find.text(S.testChecksConfirmTitle), findsOneWidget);
      await tester.tap(find.text(S.cancel));
      await tester.pumpAndSettle();
      expect(parts.backend.requests.where((r) => r.method == 'PUT'), isEmpty);
      expect(find.text(S.testChecksOff), findsOneWidget);
    });

    testWidgets('choosing test checks marks the scanner and every result',
        (tester) async {
      final parts = await pumpApp(tester,
          signedIn: true, user: {'sandbox_available': true});
      await tester.tap(find.byTooltip(S.account));
      await tester.pumpAndSettle();
      await tester.tap(find.text(S.testChecksSwitch));
      await tester.pumpAndSettle();
      await tapAndWait(
          tester, find.widgetWithText(FilledButton, S.testChecksConfirm));
      final put = parts.backend.requests.last;
      expect(put.method, 'PUT');
      expect(jsonDecode(put.body), {'environment': 'sandbox'});
      expect(find.text(S.testChecksOn), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text(S.sandboxBadge), findsOneWidget);
      expect(find.text(S.sandboxNotice), findsOneWidget);
    });

    testWidgets('going back to official checks is not asked', (tester) async {
      final parts = await pumpApp(tester,
          signedIn: true,
          user: {'environment': 'sandbox', 'sandbox_available': true});
      await tester.tap(find.byTooltip(S.account));
      await tester.pumpAndSettle();
      expect(find.text(S.testChecksOn), findsOneWidget);
      await tapAndWait(tester, find.text(S.testChecksSwitch));
      expect(find.text(S.testChecksConfirmTitle), findsNothing);
      expect(jsonDecode(parts.backend.requests.last.body),
          {'environment': 'production'});
      expect(find.text(S.testChecksOff), findsOneWidget);
    });

    testWidgets('unavailable test checks: the switch is off and says why',
        (tester) async {
      final parts = await pumpApp(tester, signedIn: true);
      await tester.tap(find.byTooltip(S.account));
      await tester.pumpAndSettle();
      expect(find.text(S.testChecksUnavailable), findsOneWidget);
      final tile = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
      expect(tile.onChanged, isNull);
      await tester.tap(find.text(S.testChecksSwitch));
      await tester.pumpAndSettle();
      expect(find.text(S.testChecksConfirmTitle), findsNothing);
      expect(parts.backend.requests.where((r) => r.method == 'PUT'), isEmpty);
    });

    testWidgets('a failed change says so and changes nothing', (tester) async {
      final parts = await pumpApp(tester,
          signedIn: true, user: {'sandbox_available': true});
      parts.backend.answer = (request) => request.method == 'PUT'
          ? http.Response('', 500)
          : http.Response('', 204);
      await tester.tap(find.byTooltip(S.account));
      await tester.pumpAndSettle();
      await tester.tap(find.text(S.testChecksSwitch));
      await tester.pumpAndSettle();
      await tapAndWait(
          tester, find.widgetWithText(FilledButton, S.testChecksConfirm));
      expect(find.text(S.environmentChangeFailed), findsOneWidget);
      expect(find.text(S.testChecksOff), findsOneWidget);
    });

    testWidgets('a session from before the setting asks the backend for it',
        (tester) async {
      final parts = _Parts(
          store: MemorySecretStore({
        ScannerSession.refreshTokenKey: 'fqr_${'a' * 43}',
        ScannerSession.baseKey: _base,
        ScannerSession.nameKey: 'Ada',
      }));
      parts.backend.answer =
          (request) => request.url.path.endsWith('/api/session/refresh')
              ? http.Response(
                  jsonEncode({
                    'access_token': 'access-2',
                    'token_type': 'Bearer',
                    'expires_in': 900,
                    'refresh_token': 'fqr_${'b' * 43}',
                    'user': {'name': 'Ada', 'sandbox_available': true},
                  }),
                  200)
              : http.Response('', 204);
      await tester.runAsync(() => parts.session.restore());
      await tester.pumpWidget(FnInvoiceVerifierApp(
        controller: VerificationController(_StubVerifier()),
        session: SessionParts(
          session: parts.session,
          signIn: parts.controller,
          platform: parts.platform,
          zanablerUrl: Uri.parse('https://zanabler.com'),
        ),
      ));
      await tester.pump();
      await tester.tap(find.byTooltip(S.account));
      await tester.runAsync(_settle);
      await tester.pumpAndSettle();
      expect(parts.backend.requests.single.url.path,
          '/scanner/api/session/refresh');
      expect(find.text(S.testChecksOff), findsOneWidget);
      expect(
          tester.widget<SwitchListTile>(find.byType(SwitchListTile)).onChanged,
          isNotNull);
    });

    testWidgets('signing out returns to the sign-in screen', (tester) async {
      await pumpApp(tester, signedIn: true);
      await tester.tap(find.byTooltip(S.account));
      await tester.pumpAndSettle();
      await tapAndWait(tester, find.text(S.signOut));
      expect(find.text(S.signIn), findsOneWidget);
    });
  });
}
