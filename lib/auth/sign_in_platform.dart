import 'dart:async';
import 'dart:io' show Platform;

import 'package:app_links/app_links.dart';
import 'package:url_launcher/url_launcher.dart';

/// What the sign-in needs from the phone: a browser, and the links that
/// open the app. Replaced in tests.
abstract interface class SignInPlatform {
  /// Opens [uri] in the system browser (Custom Tabs on Android, Safari's
  /// view on iOS); never in a WebView. False when no browser opened.
  Future<bool> openBrowser(Uri uri);

  /// Closes the browser view opened by [openBrowser], when the platform can.
  Future<void> closeBrowser();

  /// Opens [uri] outside the app (Zanabler's account pages).
  Future<bool> openExternal(Uri uri);

  /// The verified links that open the app: the one that started it, then
  /// any that arrive while it runs.
  Stream<Uri> get links;

  /// A short label for this device, shown to the operator.
  String get deviceLabel;
}

class PhoneSignInPlatform implements SignInPlatform {
  PhoneSignInPlatform([AppLinks? appLinks]) : _appLinks = appLinks ?? AppLinks();

  final AppLinks _appLinks;

  @override
  Future<bool> openBrowser(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.inAppBrowserView);

  @override
  Future<void> closeBrowser() async {
    try {
      await closeInAppWebView();
    } on Object {
      // Not every platform can close it; the app is in front anyway.
    }
  }

  @override
  Future<bool> openExternal(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);

  // app_links' stream also delivers the link that started the app.
  @override
  Stream<Uri> get links => _appLinks.uriLinkStream;

  @override
  String get deviceLabel => Platform.isAndroid
      ? 'Android phone'
      : Platform.isIOS
          ? 'iPhone or iPad'
          : Platform.operatingSystem;
}
