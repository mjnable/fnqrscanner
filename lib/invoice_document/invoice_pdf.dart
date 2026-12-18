import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'receipt.dart';

/// Draws an [InvoiceReceipt] as an 80 mm receipt PDF: one page, as long as
/// the receipt.
///
/// The fonts are passed in (Roboto Mono, from the app's assets) so that
/// accents render on every phone and the PDF matches the screen.
abstract final class InvoicePdf {
  static const double _base = 7.5;

  static Future<Uint8List> build(
    InvoiceReceipt receipt, {
    required ByteData regularFont,
    required ByteData boldFont,
  }) {
    final regular = pw.Font.ttf(regularFont);
    final bold = pw.Font.ttf(boldFont);
    final doc = pw.Document(
      title: receipt.title,
      subject: ReceiptLabels.copyTitle,
      creator: 'FN QR Scanner',
      producer: 'FN QR Scanner',
    );
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80.copyWith(
          marginLeft: 4 * PdfPageFormat.mm,
          marginRight: 4 * PdfPageFormat.mm,
          marginTop: 6 * PdfPageFormat.mm,
          marginBottom: 6 * PdfPageFormat.mm,
        ),
        theme: pw.ThemeData.withFont(base: regular, bold: bold).copyWith(
          defaultTextStyle: pw.TextStyle(
            font: regular,
            fontBold: bold,
            fontSize: _base,
            lineSpacing: 1.5,
          ),
        ),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [for (final line in receipt.lines) _line(line)],
        ),
      ),
    );
    return doc.save();
  }

  static pw.Widget _line(ReceiptLine line) => switch (line) {
        ReceiptText(:final text, :final align, :final bold, :final size) =>
          pw.Text(
            text,
            textAlign: align == ReceiptAlign.center
                ? pw.TextAlign.center
                : pw.TextAlign.left,
            style: pw.TextStyle(
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              fontSize: switch (size) {
                ReceiptSize.small => _base - 1,
                ReceiptSize.normal => _base,
                ReceiptSize.large => _base + 2,
              },
            ),
          ),
        ReceiptPair(:final label, :final value, :final bold) => pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                flex: 5,
                child: pw.Text(label, style: _weight(bold)),
              ),
              pw.SizedBox(width: 4),
              pw.Expanded(
                flex: 6,
                child: pw.Text(value,
                    textAlign: pw.TextAlign.right, style: _weight(bold)),
              ),
            ],
          ),
        ReceiptItemRow(
          :final name,
          :final quantityTimesPrice,
          :final amount,
          :final header
        ) =>
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 1),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                    flex: 5, child: pw.Text(name, style: _weight(header))),
                pw.SizedBox(width: 3),
                pw.Expanded(
                  flex: 4,
                  child: pw.Text(quantityTimesPrice,
                      textAlign: pw.TextAlign.center, style: _weight(header)),
                ),
                pw.SizedBox(width: 3),
                pw.Expanded(
                  flex: 3,
                  child: pw.Text(amount,
                      textAlign: pw.TextAlign.right, style: _weight(header)),
                ),
              ],
            ),
          ),
        ReceiptRule(:final dashed) => pw.Container(
            margin: const pw.EdgeInsets.symmetric(vertical: 3),
            decoration: pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(
                  width: 0.6,
                  style: dashed ? pw.BorderStyle.dashed : pw.BorderStyle.solid,
                ),
              ),
            ),
          ),
        ReceiptGap() => pw.SizedBox(height: 6),
        ReceiptQr(:final data) => pw.Center(
            child: pw.BarcodeWidget(
              barcode: pw.Barcode.qrCode(),
              data: data,
              width: 32 * PdfPageFormat.mm,
              height: 32 * PdfPageFormat.mm,
            ),
          ),
      };

  static pw.TextStyle _weight(bool bold) => pw.TextStyle(
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal);
}
