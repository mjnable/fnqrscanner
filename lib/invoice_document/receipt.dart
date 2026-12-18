// The invoice as a printed DGI receipt, independent of how it is drawn.
//
// The layout follows the DGI's printable specification for normalised
// invoices (content, and the order of its example receipt): seller, invoice
// references, buyer, items, totals per tax group, payment, then the security
// elements and the QR code. Labels are French, as on the receipt.
//
// Only what FN Reader API returned is shown: a missing value leaves its line
// out. The API has no RCCM, ISF or item type (BIE/SER), so those never
// appear. The screen (ReceiptView) and the PDF (InvoicePdf) both draw these
// lines, so they always match.

import '../models/invoice.dart';
import 'receipt_format.dart';

enum ReceiptAlign { left, center }

enum ReceiptSize { small, normal, large }

/// One line (or block) of the receipt.
sealed class ReceiptLine {
  const ReceiptLine();
}

/// Free text, possibly wrapping over several lines.
final class ReceiptText extends ReceiptLine {
  const ReceiptText(
    this.text, {
    this.align = ReceiptAlign.center,
    this.bold = false,
    this.size = ReceiptSize.normal,
  });

  final String text;
  final ReceiptAlign align;
  final bool bold;
  final ReceiptSize size;
}

/// A label on the left and its value on the right.
final class ReceiptPair extends ReceiptLine {
  const ReceiptPair(this.label, this.value, {this.bold = false});

  final String label;
  final String value;
  final bool bold;
}

/// One row of the items table: `# Nom | Qté x P.U. | T.T.C.`.
final class ReceiptItemRow extends ReceiptLine {
  const ReceiptItemRow(this.name, this.quantityTimesPrice, this.amount,
      {this.header = false});

  final String name;
  final String quantityTimesPrice;
  final String amount;

  /// The table's column titles.
  final bool header;
}

/// A horizontal rule.
final class ReceiptRule extends ReceiptLine {
  const ReceiptRule({this.dashed = false});

  final bool dashed;
}

/// Vertical space between blocks.
final class ReceiptGap extends ReceiptLine {
  const ReceiptGap();
}

/// The invoice's QR code, from the exact text the API returned.
final class ReceiptQr extends ReceiptLine {
  const ReceiptQr(this.data);

  final String data;
}

/// The French labels of the receipt.
abstract final class ReceiptLabels {
  static const copyTitle = 'COPIE DE VÉRIFICATION';
  static const notOriginal = "Ce document n'est pas l'original de la facture.";
  static String verifiedAt(String when) =>
      'Données de SYGDEF (DGI) obtenues via FN Reader API le $when.';
  static const verifiedAtUnknown =
      'Données de SYGDEF (DGI) obtenues via FN Reader API.';

  static const nif = 'NIF :';
  static const pointOfSale = 'Point de vente :';
  static const phone = 'TEL :';
  static const email = 'Email :';
  static const number = 'No :';
  static const date = 'Date :';
  static const operator = 'Vendeur :';
  static const buyerType = "Type de l'acheteur :";
  static const buyerNif = "NIF de l'acheteur :";
  static const buyerName = "Nom de l'acheteur :";
  static const buyerAddress = "Adresse de l'acheteur :";
  static const buyerContact = "Contact de l'acheteur :";
  static const columnName = '# Nom';
  static const columnQuantity = 'Qté x P.U.';
  static const columnAmount = 'T.T.C.';
  static const totalVat = 'Total TVA';
  static const totalInclTax = 'TOTAL TTC';
  static const totalInclTaxUsd = 'TOTAL TTC (USD)';
  static const exchangeRate = 'Taux de change :';
  static const paymentMethod = 'Mode de paiement :';
  static const paidInUsd = 'Payé en USD :';
  static const itemCount = "Nombre d'articles :";
  static const defCode = 'CODE DEF/DGI';
  static const defNim = 'DEF NIM :';
  static const defCounters = 'DEF Compteurs :';
  static const defTime = 'DEF Heure :';
}

/// A verified invoice laid out as a receipt.
class InvoiceReceipt {
  InvoiceReceipt._(this.invoice, this.lines);

  final Invoice invoice;
  final List<ReceiptLine> lines;

  /// A file name for the PDF: `facture-<number or code>.pdf`, with only
  /// letters, digits and dashes.
  String get fileName {
    final base = invoice.attributes.number ?? invoice.id;
    final safe = base
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return 'facture-${safe.isEmpty ? 'fn' : safe}.pdf';
  }

  /// A short title, e.g. "FACTURE DE VENTE 2200000021/2026".
  String get title {
    final a = invoice.attributes;
    return [a.kind ?? 'Facture', if (a.number != null) a.number!].join(' ');
  }

  factory InvoiceReceipt.of(Invoice invoice) {
    final a = invoice.attributes;
    final currency = a.totals?.currency;
    final lines = <ReceiptLine>[];

    void text(String? value,
        {ReceiptAlign align = ReceiptAlign.center,
        bool bold = false,
        ReceiptSize size = ReceiptSize.normal}) {
      if (_blank(value)) return;
      lines.add(
          ReceiptText(value!.trim(), align: align, bold: bold, size: size));
    }

    void pair(String label, String? value, {bool bold = false}) {
      if (_blank(value)) return;
      lines.add(ReceiptPair(label, value!.trim(), bold: bold));
    }

    String? money(String? amount) =>
        amount == null ? null : ReceiptFormat.money(amount, currency);

    // Copy mark: this is a reproduction, never the original invoice.
    lines.add(const ReceiptText(ReceiptLabels.copyTitle,
        bold: true, size: ReceiptSize.small));
    lines.add(const ReceiptRule(dashed: true));
    lines.add(const ReceiptGap());

    // Seller.
    final seller = a.seller;
    if (seller != null) {
      text(seller.name, bold: true, size: ReceiptSize.large);
      for (final line in seller.address) {
        text(line);
      }
      if (!_blank(seller.phone)) {
        text('${ReceiptLabels.phone} ${seller.phone!.trim()}');
      }
      if (!_blank(seller.email)) {
        text('${ReceiptLabels.email} ${seller.email!.trim()}');
      }
      lines.add(const ReceiptGap());
      pair(ReceiptLabels.nif, seller.nif);
      pair(ReceiptLabels.pointOfSale, seller.pointOfSale);
      lines.add(const ReceiptGap());
    }

    // Invoice references.
    text(a.kind, bold: true);
    if (!_blank(a.number)) {
      text('${ReceiptLabels.number} ${a.number!.trim()}', bold: true);
    }
    if (!_blank(a.issuedAt)) {
      text('${ReceiptLabels.date} ${ReceiptFormat.localDateTime(a.issuedAt!)}');
    }
    lines.add(const ReceiptGap());

    // Operator and buyer.
    final before = lines.length;
    pair(ReceiptLabels.operator, seller?.operator);
    final client = a.client;
    if (client != null) {
      pair(ReceiptLabels.buyerType, client.type);
      pair(ReceiptLabels.buyerNif, client.nif);
      pair(ReceiptLabels.buyerName, client.name);
      pair(ReceiptLabels.buyerAddress, client.address);
      pair(ReceiptLabels.buyerContact, client.contact);
      for (final extra in client.extra.entries) {
        pair('${extra.key} :', extra.value);
      }
    }
    if (lines.length > before) lines.add(const ReceiptGap());

    // Items.
    final items = a.items ?? const <InvoiceItem>[];
    if (items.isNotEmpty) {
      lines.add(const ReceiptRule());
      lines.add(const ReceiptItemRow(ReceiptLabels.columnName,
          ReceiptLabels.columnQuantity, ReceiptLabels.columnAmount,
          header: true));
      for (final (index, item) in items.indexed) {
        final position = item.position ?? index + 1;
        final groups =
            item.taxGroups.isEmpty ? '' : ' (${item.taxGroups.join('-')})';
        final quantity = item.quantity;
        final unitPrice = item.unitPrice;
        final qtyPrice = switch ((quantity, unitPrice)) {
          (final q?, final p?) =>
            '${ReceiptFormat.decimal(q)} x ${ReceiptFormat.decimal(p)}',
          (final q?, null) => ReceiptFormat.decimal(q),
          _ => '',
        };
        lines.add(ReceiptItemRow(
          '$position ${item.designation?.trim() ?? '—'}$groups',
          qtyPrice,
          item.amount == null ? '' : ReceiptFormat.decimal(item.amount!),
        ));
      }
      lines.add(const ReceiptRule(dashed: true));
      lines.add(const ReceiptGap());
    }

    // Totals per tax group, then the invoice totals.
    for (final tax in a.taxes ?? const <TaxRow>[]) {
      pair(tax.label ?? tax.group ?? '—', money(tax.amount));
    }
    final totals = a.totals;
    if (totals != null) {
      pair(ReceiptLabels.totalVat, money(totals.vat));
      if (!_blank(totals.totalInclTax)) {
        lines.add(const ReceiptGap());
        pair(ReceiptLabels.totalInclTax, money(totals.totalInclTax),
            bold: true);
      }
      pair(
        ReceiptLabels.totalInclTaxUsd,
        totals.totalInclTaxUsd == null
            ? null
            : ReceiptFormat.money(totals.totalInclTaxUsd!, 'USD'),
      );
      if (!_blank(totals.exchangeRate)) {
        final date = _blank(totals.exchangeRateDate)
            ? ''
            : ' (${ReceiptFormat.date(totals.exchangeRateDate!)})';
        pair(ReceiptLabels.exchangeRate,
            '1 USD = ${ReceiptFormat.money(totals.exchangeRate!, 'CDF')}$date');
      }
      if (!_blank(totals.amountInWords)) {
        lines.add(const ReceiptGap());
        text(totals.amountInWords, size: ReceiptSize.small);
      }
    }
    lines.add(const ReceiptGap());

    // Payment.
    final payment = a.payment;
    pair(ReceiptLabels.paymentMethod, payment?.method);
    pair(
      ReceiptLabels.paidInUsd,
      payment?.paidInUsd == null
          ? null
          : ReceiptFormat.money(payment!.paidInUsd!, 'USD'),
    );
    pair(ReceiptLabels.itemCount, totals?.itemCount?.toString());

    // The seller's free text.
    if (a.comments.isNotEmpty) {
      lines.add(const ReceiptGap());
      for (final comment in a.comments) {
        text(comment, size: ReceiptSize.small);
      }
    }

    // Security elements.
    final security = a.security;
    lines.add(const ReceiptGap());
    lines.add(const ReceiptText(ReceiptLabels.defCode));
    text(security?.defCode ?? invoice.id, bold: true);
    pair(ReceiptLabels.defNim, security?.nid ?? a.nid);
    pair(ReceiptLabels.defCounters, security?.counters);
    if (!_blank(security?.signedAt)) {
      pair(ReceiptLabels.defTime,
          ReceiptFormat.localDateTime(security!.signedAt!));
    }
    if (!_blank(security?.qr)) {
      lines.add(const ReceiptGap());
      lines.add(ReceiptQr(security!.qr!));
    }

    // Copy mark again, with when and where the data came from.
    lines.add(const ReceiptGap());
    lines.add(const ReceiptRule(dashed: true));
    lines.add(const ReceiptText(ReceiptLabels.copyTitle,
        bold: true, size: ReceiptSize.small));
    lines.add(
        const ReceiptText(ReceiptLabels.notOriginal, size: ReceiptSize.small));
    final checkedAt =
        a.checkedAt == null ? null : ReceiptFormat.instant(a.checkedAt!);
    lines.add(ReceiptText(
      checkedAt == null
          ? ReceiptLabels.verifiedAtUnknown
          : ReceiptLabels.verifiedAt(checkedAt),
      size: ReceiptSize.small,
    ));

    return InvoiceReceipt._(invoice, List.unmodifiable(lines));
  }

  static bool _blank(String? value) => value == null || value.trim().isEmpty;
}
