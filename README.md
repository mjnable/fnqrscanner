# FN QR Scanner

[![CI](https://github.com/mjnable/fnqrscanner/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/mjnable/fnqrscanner/actions/workflows/ci.yml)

A Flutter app that scans the QR code printed on a DRC normalised (electronic)
invoice and verifies it with [FN Reader API](https://fnreaderapi.com).

The app is a client of FN Reader API and nothing else. It has no backend, no
invoice database and no manual entry. It sends the QR text, unchanged, to the
one documented scanner endpoint and shows what the API answers.

> **Before you ship:** read [Authentication](#authentication-read-before-shipping).
> FN Reader API currently offers no credential that a distributed mobile app
> can hold safely. The app is built so this can be resolved without changing
> its code, but a release build needs one of the routes described there.

## API contract used

Source: [`docs/fnreaderapi/open-api.json`](docs/fnreaderapi/open-api.json)
(FN Reader API 1.1.0, OpenAPI 3.1.1), downloaded from
https://fnreaderapi.com/openapi.json.

| | |
|---|---|
| Request | `GET {base}/api/invoices?filter[qr]=<URL-encoded QR text>` (operation `scanInvoice`) |
| Headers | `Accept: application/vnd.api+json`, `Authorization: Bearer <token>` |
| QR text | Sent exactly as decoded by the camera, percent-encoded (`Uri.encodeComponent`). Never split or normalised. Max 1024 characters (the API rejects longer text). |
| Timeout | 75 s by default; never less than the documented 70 s |
| Format | JSON:API 1.1. Decimals are strings and are shown as-is, never converted to floating point. |

### How each answer is shown

| API answer | Screen | Retry offered |
|---|---|---|
| `200`, `data: [invoice]`, `status: verified` | **Invoice verified** (green), with the invoice header (seller, NIF, date, client, Code DEF/DGI, total) and **View invoice** / **Share PDF** | — |
| `200`, `data: [invoice]`, `status: found` | **Invoice verified**, with a note that the registry returned no details | — |
| `200`, `data: []` | **Invoice not verified** (amber), with SYGDEF's `meta.message` if given. Never called forged. | — |
| `200` from another environment than the build's (`meta.environment`) | **App set up for another service** (grey). The result is not shown: see [Sandbox and Production](#sandbox-and-production). | No |
| `400` `invalid-qr` | **Not an invoice QR code** (amber) | — |
| `503` (`registry-unavailable`) | **Verification unavailable** (blue). Says nothing about the invoice. | Yes, after `Retry-After` |
| `503` `environment-unavailable` | **Verification unavailable** (blue), saying the service cannot check invoices for this app now | Yes, after `Retry-After` |
| `429` `quota-exceeded` | **Test requests used up** (grey): the sandbox's requests for the month are used (every request counts, refused ones included) | No: they come back next month |
| `429` | **Too many requests** (grey) | Yes, after `Retry-After` |
| other `5xx` | **Service error** (grey) | Yes |
| no connection / TLS failure | **No connection** (grey) | Yes |
| no answer in time | **No answer in time** (grey) | Yes |
| `401` | **App not authorised** (grey) | No: retrying cannot help |
| anything else (other `400` codes, unreadable body, unknown `status`) | **Something went wrong** (grey) | Yes |

### The invoice and its PDF

**View invoice** shows the invoice as an 80 mm receipt, laid out after the
DGI's [printable invoice specification](https://fiscalis-api.github.io/fiscalis-docs/en/docs/DGI/printable-specification):
seller, invoice type, number and date, buyer, items, tax per group, totals,
payment, the DEF/DGI security data and the QR code. Labels are in French, as
on a DGI invoice. A line is left out when the API didn't return its value.
The API doesn't provide the seller's RCCM, the ISF number or each item's type
(BIE/SER), so those never appear.

**Share PDF** makes a PDF of the same receipt (`facture-<number>.pdf`) and
opens the phone's share menu (WhatsApp, email, Drive, print…). The screen and
the PDF are drawn from one layout (`lib/invoice_document/receipt.dart`), so
they always match.

Both are marked **COPIE DE VÉRIFICATION** at the top and bottom, with "Ce
document n'est pas l'original de la facture" and the date the data was read
from SYGDEF via FN Reader API, so a shared PDF can't pass for the original
invoice. PDFs are written to the app's cache and deleted the next time the
app starts.

### Retry

While the `Retry-After` delay runs, the **Try again** button is disabled and
counts down.

In debug builds, technical results also show a **Diagnostics** panel (HTTP
status, error codes and titles). The QR text is never logged or shown in
diagnostics.

## Authentication (read before shipping)

The only authentication method FN Reader API documents is **OAuth 2.0 client
credentials**. A client ID and **secret** are exchanged at
`POST /oauth/token` (form-encoded, HTTP Basic) for a bearer token that lasts
about an hour. The spec defines no scopes and no public-client flow.

A client secret inside an APK or IPA can be extracted by anyone who installs
the app, so a distributed build never holds the secret. Only development
builds may call `/oauth/token` themselves (`client-credentials`, below).
Authentication sits behind one interface,
[`TokenProvider`](lib/auth/token_provider.dart), and the rest of the app does
not depend on how a token is obtained.

### Implemented now

| `FN_API_AUTH` | Behaviour | Use |
|---|---|---|
| `client-credentials` | Gets its own bearer tokens with `FN_API_CLIENT_ID` and `FN_API_CLIENT_SECRET` at `POST /oauth/token`, reuses each until a minute before it expires, and gets a new one after a 401 | **Development only: the easiest way to test.** The secret is compiled into the build, so anyone who has that build can extract it and use your credential. Debug and profile builds only: release builds refuse this mode (scans end on "App not authorised"), and the release workflow fails if it is set. Never share such a build; if one leaks, revoke the credential in the developer portal. |
| `dev-token` (default) | Sends `FN_API_DEV_TOKEN` as the bearer token | **Development only.** The token expires after about an hour, and it is compiled into the build, so anyone who has that build can read it. Never distribute such a build. |
| `none` | Sends no `Authorization` header | For a proxy that adds the credential server-side (route 1 below) |
| `session` | People sign in with their Zanabler account; the app sends their own short-lived token to the FN QR Scanner backend (`FN_API_BASE_URL=https://fnreaderapi.com/scanner`) | **Release builds.** The app holds no API credential. See [Signing in](#signing-in-fn_api_authsession). |

### Routes to production (one is needed)

Route 1 now exists: the **FN QR Scanner backend**, a module of FN Reader API
served at `https://fnreaderapi.com/scanner`. It holds the credential, signs
people in with Zanabler and gives each person a monthly allowance. Builds use
it with `FN_API_AUTH=session` (see [Signing in](#signing-in-fn_api_authsession)).
The other routes are kept below for reference.

1. **A proxy you run.** It holds the client secret, gets and refreshes tokens,
   and forwards `GET /api/invoices?filter[qr]=…` unchanged, returning FN Reader
   API's answer as it is. App change: none. Build with
   `FN_API_BASE_URL=<proxy URL>` and `FN_API_AUTH=none`. The proxy must protect
   itself from abuse (rate limits, and ideally Play Integrity or App Attest),
   because anyone can call it.
2. **A token broker you run.** It hands the app short-lived FN Reader API
   tokens. App change: one new `TokenProvider` class. This is no simpler than
   route 1 and gives every device a token with the credential's full access,
   so route 1 is preferable.
3. **An FN Reader API change (direct mobile client, no server of yours).** The
   minimum capability needed is a credential that is safe to publish: for
   example, a public client or publishable key that can only call
   `scanInvoice` (and `showInvoice`), with quotas enforced server-side per
   key or installation, and preferably bound to app attestation. App change:
   one new `TokenProvider` (or none, if the key is sent as a bearer token).

### Development credentials

Create an application and an API credential in the FN Reader API developer
portal. Prefer a separate credential for development, so that it can be
revoked without affecting anything else. For `client-credentials`, put its
client ID and secret in `config/dev.json` (see "Configure the API connection").

For `dev-token` instead, get a token yourself:

```sh
curl -u "$CLIENT_ID:$CLIENT_SECRET" \
  -d grant_type=client_credentials \
  https://fnreaderapi.com/oauth/token
```

Copy `access_token` from the JSON answer into `FN_API_DEV_TOKEN`. The secret
then stays out of the app, but the token lasts only about an hour.

## Signing in (`FN_API_AUTH=session`)

- **Who can sign in:** anyone with a Zanabler account, including accounts
  created on Zanabler with Google. "Sign in with Zanabler" opens the system
  browser (Custom Tabs on Android, Safari's view on iOS), never a WebView.
- **Coming back to the app:** after Zanabler, the backend sends the browser to
  `https://fnreaderapi.com/scanner/app/signed-in?code=…`. That address is a
  verified link (Android App Link, iOS universal link), so only this app,
  signed with the certificate the site names, receives the one-time code
  (valid 60 seconds, used once). The app accepts a code only within ten
  minutes of a "Sign in" tapped in the app itself, so a link someone sends
  you cannot sign your app in to their account.
- **Tokens:** the access token (15 minutes) stays in memory; the refresh token
  is kept in the phone's secure storage (Android Keystore, iOS Keychain, this
  device only) and replaced on every use. Android backups are off, so it never
  leaves the phone. A refused refresh token signs the person out.
- **Limits:** each person has their own monthly allowance (20 requests by
  default), taken from the service's monthly budget. Results show "Your
  requests this month: 3 of 20 (17 left)". When it is used up the app says
  "Your monthly limit is reached", or "The service is full this month" when
  the service's budget is, with the date it starts again.
- **Account:** the account button shows "Signed in as {name}" (the Zanabler
  account's name) and links to Zanabler to manage or close the account. The
  app never changes account details. **Sign out** ends this device's session.
  **Delete my data** deletes the person's FN QR Scanner data on the backend
  (their sessions on every device and their usage history) and signs out;
  their Zanabler account stays open. So that deleting does not reset the
  monthly limit, the month's request count is kept until the month ends under
  a keyed hash of the account (not its id or name), and signing in again that
  month continues from it. Every request to the backend counts against the
  allowance, including `GET /scanner/api/me` (which the app does not call
  today).

### Trying it on the Android emulator against local servers

You need FN Reader API on `http://127.0.0.1:8001` (with the Scanner module
configured) and Zanabler on `http://localhost:8000`, the FN QR Scanner client
registered in your local Zanabler with the redirect address
`http://127.0.0.1:8001/scanner/auth/callback`.

1. Let the emulator reach both servers as `127.0.0.1` and `localhost`:

   ```sh
   adb reverse tcp:8001 tcp:8001
   adb reverse tcp:8000 tcp:8000
   ```

2. `config/dev.json`:

   ```json
   {
     "FN_API_BASE_URL": "http://127.0.0.1:8001/scanner",
     "FN_API_AUTH": "session",
     "FN_API_ENVIRONMENT": "sandbox"
   }
   ```

   Plain http is accepted only in debug builds, and only debug builds
   register the `http://127.0.0.1:8001` link
   ([`android/app/src/debug/AndroidManifest.xml`](android/app/src/debug/AndroidManifest.xml)).
   Use `sandbox` if the local backend's credential is a sandbox one.
3. Install and run: `flutter run --dart-define-from-file=config/dev.json`.
4. An http link cannot be verified, so approve it once for the debug app:

   ```sh
   adb shell pm set-app-links-user-selection --user cur --package com.fnreaderapi.fnqrscanner true 127.0.0.1
   ```

### Before the first release with sign-in

The backend must be set up first: its Zanabler client, its FN Reader
credential and its app links. FN Reader API's deployment guide
(`docs/deployment.md`, section 7b, in the fnreaderapi repository) lists the
steps; push a version tag only after its step 6. Several fingerprints can be
given in `.env`, separated by commas.

- **Android:** the backend must name the app's signing certificate in
  `/.well-known/assetlinks.json`. Set `APP_SCANNER__APP_LINKS__ANDROID__PACKAGE`
  (`com.fnreaderapi.fnqrscanner`) and the SHA-256 fingerprint of the release
  key (`keytool -list -v -keystore upload-keystore.jks -alias upload`), and of
  Google Play's app signing key if Play signs the app. A debug-signed APK
  cannot receive the sign-in link: sign releases with your key (below).
- **iOS:** waits for the Apple developer account. The app declares
  `applinks:fnreaderapi.com`
  ([`ios/Runner/Runner.entitlements`](ios/Runner/Runner.entitlements)); the
  backend's `apple-app-site-association` stays empty until the team id is
  known, and there is no iOS release job yet. The iOS code has not been built
  or run (no Mac was available).

## Set up

Requirements:

- Flutter 3.47 or newer. The app uses `package:material_ui`, which is where
  the Material widgets moved in Flutter 3.47. It was built and tested with
  Flutter 3.50.2.
- For Android: the Android SDK, from Android Studio or the command-line tools.
- For iOS: a Mac with Xcode.

The `android/` and `ios/` folders are in the repository, with the application
ID `com.fnreaderapi.fnqrscanner` on both platforms. If they ever need
regenerating, run:

```sh
flutter create . --project-name fn_qr_scanner --org com.fnreaderapi --platforms android,ios
dart run tool/configure_platforms.dart
flutter pub get
```

`flutter create .` does not overwrite existing files, but it derives IDs from
`--org` and `--project-name` (`com.fnreaderapi.fn_qr_scanner`): check that any
regenerated file still says `com.fnreaderapi.fnqrscanner`.
[`tool/configure_platforms.dart`](tool/configure_platforms.dart) adds:

- Android: `INTERNET` permission in the main manifest (the generated
  manifest lacks it, so release builds could not reach the API), `CAMERA`
  permission, and the app label.
- iOS: `NSCameraUsageDescription` (without it, iOS terminates the app when it
  opens the camera) and the display name.

If `pod install` reports that `mobile_scanner` needs a higher iOS version,
raise `platform :ios, '…'` in `ios/Podfile` to the version it names.

If the first Android build fails with "Android sdkmanager did not install NDK
<version>", Gradle could not download the NDK by itself. This happens with
recent command-line tools, where `sdkmanager` forwards to the `android` CLI.
Install the version named in the error yourself, for example
`android sdk install ndk/28.2.13676358`, then build again.

## Configure the API connection

All settings are compile-time `--dart-define` values, read in
[`lib/config/api_config.dart`](lib/config/api_config.dart). The simplest way
is a file:

```sh
cp config/dev.example.json config/dev.json   # config/*.json is git-ignored
# edit config/dev.json: paste the client ID and secret of a development credential
```

`config/dev.json` must never be committed: `.gitignore` keeps it out of git.

| Key | Default | Meaning |
|---|---|---|
| `FN_API_BASE_URL` | `https://fnreaderapi.com` | API or proxy base URL (a path prefix is kept) |
| `FN_API_AUTH` | `dev-token` | `session`, `client-credentials`, `dev-token` or `none` (see above) |
| `FN_API_CLIENT_ID` | empty | Client ID for `client-credentials`, development only |
| `FN_API_CLIENT_SECRET` | empty | Client secret for `client-credentials`, development only |
| `FN_API_DEV_TOKEN` | empty | Bearer token for `dev-token`, development only |
| `FN_API_TIMEOUT_SECONDS` | `75` | Request timeout; values under 70 are raised to 70 |
| `FN_ZANABLER_URL` | `https://zanabler.com` | Where the account screen sends people to manage or close their Zanabler account (`session` only) |
| `FN_API_ENVIRONMENT` | `production` | `sandbox` or `production`: the environment this build expects (see below). Any other value is production, and is reported in debug builds. |

In debug builds, the start screen lists configuration problems (for example,
an empty token or client secret).

## Sandbox and Production

FN Reader API has two environments. **Sandbox** checks invoices on the DGI's
development SYGDEF, for testing, with 500 requests a month per application;
**Production** checks them on the live SYGDEF. The API decides the
environment from the credential behind the token, never from the app, and
says which one answered in `meta.environment`.

The app is built for one of them with `FN_API_ENVIRONMENT`:

- **Production** (the default, for every build): results are official.
- **Sandbox**: every screen says so (a **Sandbox** badge, and a notice that
  results are tests, not official verifications), and results show the
  month's sandbox requests (`meta.usage`).

An answer from the other environment is **never shown as a result**: the app
shows **App set up for another service** instead. So a release build can
not present a test answer as an official verification, even if it is
connected with a sandbox credential by mistake. An answer without
`meta.environment` (from the API before environments) counts as production.

To test against the sandbox, create a sandbox credential (`fnr_test_…`) in
the developer portal, get a development token with it, and add
`"FN_API_ENVIRONMENT": "sandbox"` to `config/dev.json`. For production,
leave it out, or set it to `production`, with a production credential
(`fnr_live_…`) behind your token or proxy.

## Run

```sh
flutter run --dart-define-from-file=config/dev.json
```

The API's examples are fake, and a fake QR code gets **not verified**. To see
a verified result, scan a real invoice. Every check sends a real request to
SYGDEF.

You can run the app on a phone or on the Android emulator.

### On an Android phone

Turn on USB debugging on the phone (Settings → About phone → tap
*Build number* seven times, then Settings → System → Developer options → USB
debugging). Connect it, check that it appears in `flutter devices`, then use
the `flutter run` command above.

### On the Android emulator (Windows)

The emulator runs a virtual Android phone in a window on your PC. It can use
the PC's webcam as the phone's camera, so the QR scanner works.

**1. Turn on hardware acceleration (once, needs administrator rights).**
Settings → System → Optional features → More Windows features → tick
**Windows Hypervisor Platform** → OK, then restart Windows.

**2. Install the emulator and a system image (once).** Recent Android
command-line tools replace `sdkmanager` with the `android` CLI, which writes
package names with `/`:

```sh
android sdk install emulator system-images/android-37.0/google_apis/x86_64
```

With older command-line tools, use
`sdkmanager "emulator" "system-images;android-37.0;google_apis;x86_64"`.

Check that acceleration works (it should report that WHPX is installed and
usable):

```sh
"%ANDROID_HOME%\emulator\emulator.exe" -accel-check
```

**3. Create a virtual phone (once).** `avdmanager` is still included in the
command-line tools and lets you choose the system image:

```sh
avdmanager create avd -n FN_Pixel_9 -d pixel_9 -k "system-images;android-37.0;google_apis;x86_64"
```

Answer `no` when it asks about a custom hardware profile. Then open
`%USERPROFILE%\.android\avd\FN_Pixel_9.avd\config.ini` and set:

```ini
hw.camera.back=webcam0
hw.keyboard=yes
hw.ramSize=4096M
```

`webcam0` is the PC's first webcam; `hw.keyboard=yes` lets you type with the
PC keyboard.

**4. Start it and run the app.**

```sh
flutter emulators --launch FN_Pixel_9
flutter run --dart-define-from-file=config/dev.json
```

You can also pick the emulator in VS Code's device list (bottom-right of the
status bar).

**Scanning on the emulator.** The first scan asks for camera permission, then
shows the webcam picture: hold the invoice's QR code up to the webcam. To scan
an image instead, set `hw.camera.back=virtualscene` in `config.ini` and
restart the emulator. The camera then shows a virtual room, and you can load
a picture of a QR code onto its wall under Extended controls (`…`) → Camera.

## Test

```sh
flutter analyze
flutter test
```

The tests cover:

- request building and encoding
- 401 handling, timeouts and `Retry-After`
- the mapping of each API answer to a result
- duplicate-submission and retry rules
- the main screens

No network or camera is used.

GitHub Actions runs `flutter analyze` and `flutter test` on every push to
`main` and on every pull request
([`.github/workflows/ci.yml`](.github/workflows/ci.yml)). It uses the Flutter
version pinned in that file; update it there when you upgrade Flutter.

## Build

```sh
# Android
flutter build appbundle --dart-define-from-file=config/prod.json
flutter build apk       --dart-define-from-file=config/prod.json

# iOS (then archive and distribute from Xcode)
flutter build ipa       --dart-define-from-file=config/prod.json
```

`config/prod.json` must follow a [production route](#routes-to-production-one-is-needed).
For route 1, for example:

```json
{ "FN_API_BASE_URL": "https://your-proxy.example", "FN_API_AUTH": "none" }
```

Release builds are signed with your key when `android/key.properties` exists
(git-ignored), and with the debug key otherwise. See "Signing" below.

### Release builds on GitHub

[`.github/workflows/release.yml`](.github/workflows/release.yml) builds a
release APK on GitHub Actions. Before building, it runs the analyzer and the
tests.

- **Publish a release:** push a version tag. The workflow builds
  `fn-qr-scanner-1.2.3.apk` with a SHA-256 checksum and attaches both to
  a GitHub Release named after the tag.

  ```sh
  git tag v1.2.3
  git push origin v1.2.3
  ```

  The tag sets the version name (`1.2.3`), and the workflow's run number sets
  the version code, so every build can install over the previous one.
- **Build without publishing:** Actions → Release APK → Run workflow. The APK
  is attached to the run as an artifact for 30 days; the version name comes
  from `pubspec.yaml`.

The APK is public, because the repository is public. The workflow therefore
**never builds a token or a credential into it**: `FN_API_DEV_TOKEN`,
`FN_API_CLIENT_ID` and `FN_API_CLIENT_SECRET` are not used. By default a
release signs people in with Zanabler (`FN_API_AUTH=session`) through
`https://fnreaderapi.com/scanner`; the workflow fails if `session` is set with
an address that is not https or does not end with `/scanner`.

**API connection.** To change the defaults, set these as repository
*variables*, not secrets (Settings → Secrets and variables → Actions →
Variables):

| Variable | Default |
|---|---|
| `FN_API_BASE_URL` | `https://fnreaderapi.com/scanner` |
| `FN_API_AUTH` | `session` |

**Signing.** Without signing secrets, the APK is signed with a throwaway debug
key. Android accepts it for testing, but Google Play doesn't, and phones won't
accept a properly signed version as an update to it. The workflow warns about
this and marks the release as a pre-release. To sign with your own key:

1. Create an upload key once, and keep the file and passwords safe. If you
   lose them, you can't publish updates signed with that key.

   ```sh
   keytool -genkeypair -v -keystore upload-keystore.jks -storetype JKS \
     -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```

2. Add these repository *secrets* (Settings → Secrets and variables → Actions
   → Secrets):

   | Secret | Value |
   |---|---|
   | `ANDROID_KEYSTORE_BASE64` | The keystore file, base64-encoded: `base64 -w0 upload-keystore.jks` (Linux) or `[Convert]::ToBase64String([IO.File]::ReadAllBytes("upload-keystore.jks"))` (PowerShell) |
   | `ANDROID_KEYSTORE_PASSWORD` | The keystore password |
   | `ANDROID_KEY_ALIAS` | `upload` (the alias above) |
   | `ANDROID_KEY_PASSWORD` | The key password |

To sign locally, put the same values in `android/key.properties`:

```properties
storeFile=upload-keystore.jks
storePassword=…
keyAlias=upload
keyPassword=…
```

`storeFile` is relative to `android/app/`.

The application ID is `com.fnreaderapi.fnqrscanner` (`applicationId` in
`android/app/build.gradle.kts`, the bundle identifier on iOS). Google Play
never lets it change after the first upload.

## Project structure

```
lib/
  main.dart                        wiring: config -> token provider -> API client -> service -> controller
  app.dart                         MaterialApp and theme
  config/api_config.dart           --dart-define settings, 70 s minimum timeout
  auth/token_provider.dart         TokenProvider interface; static-token and no-auth versions
  auth/client_credentials_token_provider.dart  Gets tokens with a client ID and secret (development only)
  api/fn_reader_api_client.dart    HTTP: URL and encoding, headers, timeout, 401, Retry-After
  models/invoice.dart              invoice resource (all details nullable; decimals as strings)
  models/api_documents.dart        collection document and JSON:API errors
  verification/
    verification_outcome.dart      Verified / NotVerified / Unavailable / Failed
    verification_service.dart      API answer -> outcome
  state/verification_controller.dart  one check at a time, cancel, retry and Retry-After, reset
  invoice_document/
    receipt.dart                   invoice -> receipt lines (DGI layout, French labels)
    receipt_format.dart            French number and date formats, from strings (no rounding)
    invoice_pdf.dart               receipt -> 80 mm PDF
    invoice_sharer.dart            writes the PDF and opens the share menu
  ui/
    home_screen.dart               start, verifying (with Cancel) and result states
    scanner_screen.dart            camera, permission errors, lifecycle, torch, Stop scanning
    result_view.dart               result banner, retry countdown, diagnostics (debug only)
    invoice_header_card.dart       invoice header on the verified result
    invoice_screen.dart            the full invoice, with Share PDF
    receipt_view.dart              draws the receipt on screen
    share_invoice_button.dart      Share PDF button and its busy and error states
    strings.dart                   all user-facing text (ready for a French translation)
    formatting.dart                amount and date display
test/                              unit and widget tests
assets/fonts/                      Roboto Mono (SIL Open Font License, see OFL.txt)
assets/icon/                       app icon sources
tool/configure_platforms.dart      platform settings for the generated android/ and ios/ folders
docs/fnreaderapi/open-api.json     the API contract
```

Dependencies: `material_ui` (Material widgets), `http` (API calls; its
`testing.dart` is used in tests), `mobile_scanner` (camera, QR decoding,
camera permission request), `pdf` (the invoice PDF), `share_plus` (share
menu), `path_provider` (cache folder for the PDF) and `barcode_widget` (QR
code on the invoice screen). State uses
Flutter's own `ChangeNotifier`, so no state-management package is needed.

## Behaviour notes

- **One request at a time:**
  - The scanner returns only the first code it reads.
  - The controller ignores new checks while one is running.
  - The buttons are not shown while a check is running.
  - **Cancel** on the verifying screen drops the running check; its answer is
    ignored if it arrives later.
  - **Stop scanning** closes the camera without reading a code.
- **Camera:**
  - The camera stops when the app goes to the background and starts again on
    return.
  - The camera is released when the scanner closes.
  - A refused permission shows an explanation with a **Try again** button.
- **Privacy:**
  - The last QR text is kept in memory only, so it can be retried.
  - It is forgotten on **Scan another invoice** or when the app closes.
- **Language:** the interface is in English, and all its text is in
  `lib/ui/strings.dart`. The invoice screen and PDF are in French, like a DGI
  invoice; their labels are in `ReceiptLabels` in
  `lib/invoice_document/receipt.dart`.

## License

The app's code is released under the [MIT License](LICENSE). The FN Reader API
specification in [`docs/fnreaderapi/`](docs/fnreaderapi/) is included for
reference and remains under its owner's terms. The Roboto Mono font in
[`assets/fonts/`](assets/fonts/) is under the SIL Open Font License 1.1
([`OFL.txt`](assets/fonts/OFL.txt)).
