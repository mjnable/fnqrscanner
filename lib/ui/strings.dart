/// All user-facing text, in one place so that a French translation can be
/// added later (e.g. with flutter_localizations) without touching widgets.
abstract final class S {
  static const appName = 'FN QR Scanner';
  static const tagline =
      'Check a DRC normalised invoice against the DGI registry by scanning '
      'its QR code.';
  static const scanInvoice = 'Scan Invoice';
  static const scanAnother = 'Scan another invoice';
  static const retry = 'Try again';
  static String retryIn(int seconds) => 'Try again in $seconds s';

  // Scanner
  static const stopScanning = 'Stop scanning';
  static const scannerTitle = 'Scan the invoice QR code';
  static const scannerHint =
      "Point the camera at the QR code printed on the invoice.";
  static const torch = 'Flashlight';
  static const cameraPermissionTitle = 'Camera access needed';
  static const cameraPermissionBody =
      'FN QR Scanner uses the camera only to read invoice QR codes. '
      "Allow camera access in your phone's settings, then try again.";
  static const cameraErrorTitle = 'The camera could not start';
  static const cameraErrorBody =
      'Close other apps that may be using the camera, then try again.';

  // Verifying
  static const verifying = 'Verifying the invoice…';
  static const verifyingDetail =
      'Checking with the DGI registry. This can take up to a minute.';
  static const cancel = 'Cancel';

  // Verified
  static const verifiedTitle = 'Invoice verified';
  static const verifiedBody =
      'This invoice is registered with the DGI. Compare it with the paper '
      'invoice.';
  static const viewInvoice = 'View invoice';
  static const sharePdf = 'Share PDF';
  static const preparingPdf = 'Preparing the PDF…';
  static const shareFailed = 'The PDF could not be shared. Try again.';
  static const invoiceTitle = 'Invoice';
  static const foundBody =
      'The DGI registry knows this invoice but did not return its details.';

  // Not verified
  static const notVerifiedTitle = 'Invoice not verified';
  static const notInRegistryBody =
      'This invoice could not be found in the DGI registry. This does not '
      'necessarily mean that it is forged: check the QR code was scanned '
      'from the invoice itself, or ask the seller.';
  static const notAnInvoiceCodeTitle = 'Not an invoice QR code';
  static const notAnInvoiceCodeBody =
      'This QR code is not the code of a DRC normalised invoice. Scan the QR '
      'code printed on the invoice.';
  static const registryMessage = 'Registry message';

  // Unavailable
  static const unavailableTitle = 'Verification unavailable';
  static const unavailableBody =
      'The DGI registry could not be reached, so the invoice could not be '
      'checked. This says nothing about the invoice. Try again in a few '
      'moments.';

  // Technical errors
  static const noConnectionTitle = 'No connection';
  static const noConnectionBody =
      'The app could not reach the verification service. Check your internet '
      'connection and try again.';
  static const timeoutTitle = 'No answer in time';
  static const timeoutBody =
      'The verification service took too long to answer. Try again.';
  static const rateLimitedTitle = 'Too many requests';
  static const rateLimitedBody =
      'Too many requests were sent in a short time. Wait a moment, then '
      'try again.';
  static const serverTitle = 'Service error';
  static const serverBody =
      'The verification service had a problem. Try again in a few moments.';
  static const authenticationTitle = 'App not authorised';
  static const authenticationBody =
      'The verification service refused this app. Retrying will not help: '
      'the app needs to be updated or reconfigured.';
  static const unexpectedTitle = 'Something went wrong';
  static const unexpectedBody =
      'The verification service gave an answer the app did not understand. '
      'Try again; if it keeps happening, update the app.';

  static const quotaExceededTitle = 'Test requests used up';
  static const quotaExceededBody =
      'This sandbox app has used its test requests for the month. They start '
      'again on the 1st of next month (UTC).';
  static const environmentMismatchTitle = 'Answer not shown';
  static const environmentMismatchBody =
      'The answer did not say whether it was an official or a test check, so '
      'it is not shown. Update the app.';
  static const environmentUnavailableBody =
      'Checks are not available right now. This says nothing about the '
      'invoice. If you use test checks, switch back to official checks in '
      'your account.';

  // Official and test checks (the account's setting)
  static const sandboxBadge = 'Test checks';
  static const sandboxNotice =
      "Test check: results come from the DGI's development service. They "
      'are not official verifications.';
  static const officialCheck = "Official check, from the DGI's registry";
  static const checksTitle = 'Checks';
  static const testChecksSwitch = 'Test checks';
  static const testChecksOff =
      "Off: official checks, from the DGI's registry.";
  static const testChecksOn =
      "On: results come from the DGI's development service, and are not "
      'official. Test checks have their own monthly limit.';
  static const testChecksUnavailable = 'Test checks are not available now.';
  static const testChecksConfirmTitle = 'Switch to test checks?';
  static const testChecksConfirmBody =
      "Results will come from the DGI's development service. They are not "
      'official verifications: never use one to accept an invoice. The '
      'setting applies on every phone where you are signed in.';
  static const testChecksConfirm = 'Use test checks';
  static const environmentChangeFailed =
      'The setting could not be changed. Check your connection and try '
      'again.';
  static String sandboxUsage(int used, int? included, int? remaining) =>
      included == null
          ? 'Sandbox requests this month: $used'
          : 'Sandbox requests this month: $used of $included (${remaining ?? 0} left)';

  // Signed-in builds (FN QR Scanner backend)
  static const userLimitTitle = 'Your monthly limit is reached';
  static String userLimitBody(String date) =>
      'You have used your requests for this month. They start again on '
      '$date (UTC).';
  static const serviceFullTitle = 'The service is full this month';
  static String serviceFullBody(String date) =>
      'FN QR Scanner has used its capacity for this month. Checks start '
      'again on $date (UTC). This says nothing about the invoice.';
  static String myUsage(int used, int? included, int? remaining) =>
      included == null
          ? 'Your requests this month: $used'
          : 'Your requests this month: $used of $included (${remaining ?? 0} left)';

  static const signInTitle = 'Sign in to check invoices';
  static const signInBody =
      'FN QR Scanner uses your Zanabler account. You can sign in to Zanabler '
      'with Google.';
  static const signIn = 'Sign in with Zanabler';
  static const createAccount = 'No account yet? Create one on Zanabler';
  static const signInWaiting = 'Finish signing in in the browser…';
  static const signInExchanging = 'Signing you in…';
  static const signInNoBrowser =
      'No browser could be opened. Install or turn on a web browser, then '
      'try again.';
  static const signInCodeRefused =
      'Signing in took too long, or was already finished. Sign in again.';
  static const signInDeactivated =
      'This Zanabler account is disabled or closed. You can manage it on '
      'Zanabler.';
  static const signInUnavailable =
      'The service could not be reached. Check your internet connection and '
      'try again.';
  static const signedOutEnded = 'Your session ended. Sign in again.';
  static const signedOutDeleted =
      'Your FN QR Scanner data was deleted. Your Zanabler account is still '
      'open.';

  static const account = 'Account';
  static String signedInAs(String name) =>
      name.isEmpty ? 'Signed in with Zanabler' : 'Signed in as $name';
  static const accountManagedOnZanabler =
      'Your name and account details are managed on Zanabler.';
  static const manageAccount = 'Manage your Zanabler account';
  static const signOut = 'Sign out';
  static const deleteMyData = 'Delete my data';
  static const deleteTitle = 'Delete your FN QR Scanner data?';
  static const deleteBody =
      'This deletes your FN QR Scanner data: your sign-ins on every device '
      'and your usage history. So that deleting does not reset the monthly '
      "limit, this month's request count is kept until the month ends, "
      'under a code that does not name you: if you sign in again this month, '
      'you continue from it. Your Zanabler account stays open; you can close '
      'it on Zanabler.';
  static const deleteConfirm = 'Delete my data';
  static const deleting = 'Deleting your data…';
  static const deleteFailed =
      'Your data could not be deleted. Check your internet connection and '
      'try again.';
  static const closeZanablerAccount = 'Close your Zanabler account';
  static const openFailed = 'The page could not be opened.';

  static const List<String> _months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July',
    'August', 'September', 'October', 'November', 'December',
  ];

  /// "1 January 2027": the first day of the month after [now] (UTC), when
  /// monthly limits start again.
  static String nextMonthStart(DateTime now) {
    final utc = now.toUtc();
    final next = utc.month == 12
        ? DateTime.utc(utc.year + 1)
        : DateTime.utc(utc.year, utc.month + 1);
    return '1 ${_months[next.month - 1]} ${next.year}';
  }

  static const diagnostics = 'Diagnostics (debug builds only)';
  static const configProblems = 'Configuration problems (debug builds only)';

  // Invoice header (result screen)
  static const seller = 'Seller';
  static const nif = 'NIF';
  static const issuedAt = 'Date';
  static const client = 'Client';
  static const totalInclTax = 'Total incl. tax';
  static const defCode = 'Code DEF/DGI';
  static String checkedAt(String when) => 'Checked with the registry: $when';
}
