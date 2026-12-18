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
  static const environmentMismatchTitle = 'App set up for another service';
  static const environmentMismatchBody =
      'The answer came from another environment than the one this app is '
      'built for, so it is not shown. The app needs to be reconfigured.';
  static const environmentUnavailableBody =
      'The verification service cannot check invoices for this app right '
      'now. This says nothing about the invoice. Try again later.';

  // Sandbox builds
  static const sandboxBadge = 'Sandbox';
  static const sandboxNotice =
      "Sandbox: results come from the DGI's development service, for "
      'testing. They are not official verifications.';
  static String sandboxUsage(int used, int? included, int? remaining) =>
      included == null
          ? 'Sandbox requests this month: $used'
          : 'Sandbox requests this month: $used of $included (${remaining ?? 0} left)';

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
