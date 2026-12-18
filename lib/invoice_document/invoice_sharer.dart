import 'dart:io';
import 'dart:ui' show Rect;

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'invoice_pdf.dart';
import 'receipt.dart';

/// Shares a verified invoice as a PDF.
abstract interface class InvoiceSharer {
  /// Opens the system share menu (WhatsApp, email, Drive…) with the PDF.
  /// [origin] is where the share menu points on tablets.
  Future<void> share(InvoiceReceipt receipt, {Rect? origin});
}

/// Builds the PDF, writes it to the app's private cache and hands it to the
/// system share menu.
///
/// The receiving app may read the file after the share menu closes, so the
/// file is not deleted at once: the folder is emptied before each new share
/// and when the app starts ([clearSharedFiles]).
class PdfInvoiceSharer implements InvoiceSharer {
  const PdfInvoiceSharer();

  static const _folder = 'shared_invoices';
  static const _regularFont = 'assets/fonts/RobotoMono-Regular.ttf';
  static const _boldFont = 'assets/fonts/RobotoMono-Bold.ttf';

  @override
  Future<void> share(InvoiceReceipt receipt, {Rect? origin}) async {
    final bytes = await InvoicePdf.build(
      receipt,
      regularFont: await rootBundle.load(_regularFont),
      boldFont: await rootBundle.load(_boldFont),
    );
    final dir = await _sharedDir();
    await _empty(dir);
    final file = File('${dir.path}/${receipt.fileName}');
    await file.writeAsBytes(bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/pdf')],
        // The subject of an email; the share menu's title on Android.
        subject: receipt.title,
        title: receipt.title,
        sharePositionOrigin: origin,
      ),
    );
  }

  /// Deletes PDFs left from earlier shares.
  static Future<void> clearSharedFiles() async {
    try {
      await _empty(await _sharedDir());
    } on Object {
      // Best effort: the cache is the system's to clear as well.
    }
  }

  static Future<Directory> _sharedDir() async {
    final cache = await getTemporaryDirectory();
    return Directory('${cache.path}/$_folder').create(recursive: true);
  }

  static Future<void> _empty(Directory dir) async {
    await for (final entry in dir.list()) {
      await entry.delete(recursive: true);
    }
  }
}
