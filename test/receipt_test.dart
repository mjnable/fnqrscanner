import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fn_qr_scanner/invoice_document/invoice_pdf.dart';
import 'package:fn_qr_scanner/invoice_document/receipt.dart';
import 'package:fn_qr_scanner/invoice_document/receipt_format.dart';
import 'package:fn_qr_scanner/models/invoice.dart';

import 'fixtures.dart';

Invoice _invoice([Map<String, Object?>? patch]) {
  final data =
      (verifiedDocument['data']! as List).first as Map<String, Object?>;
  final json = jsonDecode(jsonEncode(data)) as Map<String, Object?>;
  final attributes = json['attributes']! as Map<String, Object?>;
  if (patch != null) attributes.addAll(patch);
  return Invoice.fromJson(json);
}

List<String> _texts(InvoiceReceipt receipt) => [
      for (final line in receipt.lines)
        switch (line) {
          ReceiptText(:final text) => text,
          ReceiptPair(:final label, :final value) => '$label | $value',
          ReceiptItemRow(
            :final name,
            :final quantityTimesPrice,
            :final amount
          ) =>
            '$name | $quantityTimesPrice | $amount',
          ReceiptQr(:final data) => 'QR $data',
          ReceiptRule() => '---',
          ReceiptGap() => '',
        },
    ];

void main() {
  group('receipt format', () {
    test('groups thousands with dots and uses a decimal comma', () {
      expect(ReceiptFormat.decimal('185041321.10'), '185.041.321,10');
      expect(ReceiptFormat.decimal('4064'), '4.064');
      expect(ReceiptFormat.decimal('-1234.5'), '-1.234,5');
      expect(ReceiptFormat.decimal('0.000001'), '0,000001');
      expect(ReceiptFormat.decimal('n/a'), 'n/a');
    });

    test('writes dates as dd/MM/yyyy', () {
      expect(ReceiptFormat.localDateTime('2026-11-30T15:08:11'),
          '30/11/2026 15:08:11');
      expect(ReceiptFormat.date('2026-11-30'), '30/11/2026');
      expect(ReceiptFormat.localDateTime('soon'), 'soon');
      expect(ReceiptFormat.instant('not a date'), isNull);
    });
  });

  group('receipt layout', () {
    test('follows the DGI receipt, with the API values', () {
      final texts = _texts(InvoiceReceipt.of(_invoice()));

      expect(
          texts,
          containsAllInOrder([
            ReceiptLabels.copyTitle,
            'FAKE SELLER SARL',
            '1 Avenue Fake',
            'NIF : | A0000001X',
            'FACTURE DE VENTE',
            'No : 2200000021/2026',
            'Date : 30/11/2026 15:08:11',
            "Type de l'acheteur : | PM",
            "Nom de l'acheteur : | FAKE CLIENT SA",
            '# Nom | Qté x P.U. | T.T.C.',
            '1 Fake item (B) | 2 x 1.000,00 | 2.000,00',
            'TVA [B] Taxable 16,00% | 320,00 CDF',
            'Total TVA | 320,00 CDF',
            'TOTAL TTC | 2.320,00 CDF',
            'Mode de paiement : | VIREMENT',
            "Nombre d'articles : | 1",
            'Fake comment',
            'CODE DEF/DGI',
            'FAKE-CODE-0000-1111-2222-3333',
            'DEF NIM : | CD00000000-1',
            'DEF Compteurs : | 44/70 FV',
            'DEF Heure : | 30/11/2026 15:08:11',
            'QR $fakeQr',
            ReceiptLabels.copyTitle,
            ReceiptLabels.notOriginal,
          ]));
      expect(
          texts.last,
          startsWith('Données de SYGDEF (DGI) obtenues via '
              'FN Reader API le '));
    });

    test('leaves out what the API did not return', () {
      final texts = _texts(InvoiceReceipt.of(_invoice()));
      expect(texts.where((t) => t.startsWith('Point de vente')), isEmpty);
      expect(texts.where((t) => t.startsWith('TEL')), isEmpty);
      expect(texts.where((t) => t.startsWith('TOTAL TTC (USD)')), isEmpty);
      expect(texts.where((t) => t.contains('RCCM')), isEmpty);
      expect(texts.where((t) => t.contains('null')), isEmpty);
    });

    test('shows USD totals and the exchange rate when given', () {
      final texts = _texts(InvoiceReceipt.of(_invoice({
        'totals': {
          'itemCount': 1,
          'vat': '320.00',
          'totalInclTax': '2320.00',
          'currency': 'CDF',
          'totalInclTaxUsd': '1.02',
          'exchangeRate': '2270.50',
          'exchangeRateDate': '2026-11-30',
          'amountInWords': 'deux mille trois cent vingt',
        },
      })));
      expect(texts, contains('TOTAL TTC (USD) | 1,02 USD'));
      expect(texts,
          contains('Taux de change : | 1 USD = 2.270,50 CDF (30/11/2026)'));
      expect(texts, contains('deux mille trois cent vingt'));
    });

    test('names the PDF after the invoice number', () {
      final receipt = InvoiceReceipt.of(_invoice());
      expect(receipt.fileName, 'facture-2200000021-2026.pdf');
      expect(receipt.title, 'FACTURE DE VENTE 2200000021/2026');
    });
  });

  group('PDF', () {
    Future<ByteData> font(String name) async =>
        ByteData.sublistView(await File('assets/fonts/$name').readAsBytes());

    test('builds a one-page PDF', () async {
      final bytes = await InvoicePdf.build(
        InvoiceReceipt.of(_invoice()),
        regularFont: await font('RobotoMono-Regular.ttf'),
        boldFont: await font('RobotoMono-Bold.ttf'),
      );
      expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
      final text = latin1.decode(bytes);
      expect(RegExp(r'/Type\s*/Page\b').allMatches(text).length, 1);
    });
  });
}
