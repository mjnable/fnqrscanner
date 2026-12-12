import 'package:material_ui/material_ui.dart';

import '../models/invoice.dart';
import 'formatting.dart';
import 'strings.dart';

/// The details of a verified invoice. Shows only what the API returned:
/// absent values and empty sections are left out.
class InvoiceDetailsView extends StatelessWidget {
  const InvoiceDetailsView({super.key, required this.invoice});

  final Invoice invoice;

  @override
  Widget build(BuildContext context) {
    final a = invoice.attributes;
    final currency = a.totals?.currency;

    final sections = <Widget?>[
      _section(S.sectionInvoice, [
        _row(S.number, a.number),
        _row(S.kind, a.kind),
        _row(S.issuedAt, _map(a.issuedAt, Format.localDateTime)),
        _row(S.defCode, invoice.id),
        _row(S.nid, a.nid),
      ]),
      if (a.seller case final seller?)
        _section(S.sectionSeller, [
          _row(S.name, seller.name),
          _row(S.nif, seller.nif),
          _row(S.pointOfSale, seller.pointOfSale),
          _row(S.address,
              seller.address.isEmpty ? null : seller.address.join('\n')),
          _row(S.phone, seller.phone),
          _row(S.email, seller.email),
          _row(S.operator, seller.operator),
        ]),
      if (a.client case final client?)
        _section(S.sectionClient, [
          _row(S.name, client.name),
          _row(S.nif, client.nif),
          _row(S.clientType, client.type),
          _row(S.address, client.address),
          _row(S.contact, client.contact),
          for (final extra in client.extra.entries) _row(extra.key, extra.value),
        ]),
      if (a.items case final items? when items.isNotEmpty)
        _section(S.sectionItems, [for (final item in items) _item(item, currency)]),
      if (a.taxes case final taxes? when taxes.isNotEmpty)
        _section(S.sectionTaxes, [
          for (final tax in taxes)
            _row(tax.label ?? tax.group ?? '—',
                _map(tax.amount, (v) => Format.money(v, currency))),
        ]),
      if (a.totals case final totals?)
        _section(S.sectionTotals, [
          _row(S.itemCount, totals.itemCount?.toString()),
          _row(S.vat, _map(totals.vat, (v) => Format.money(v, currency))),
          _row(S.totalInclTax,
              _map(totals.totalInclTax, (v) => Format.money(v, currency)),
              emphasise: true),
          _row(S.totalInclTaxUsd,
              _map(totals.totalInclTaxUsd, (v) => Format.money(v, 'USD'))),
          _row(S.exchangeRate, _map(totals.exchangeRate, Format.decimal)),
          _row(S.exchangeRateDate, totals.exchangeRateDate),
          _row(S.amountInWords, totals.amountInWords),
        ]),
      if (a.payment case final payment?)
        _section(S.sectionPayment, [
          _row(S.paymentMethod, payment.method),
          _row(S.paidInUsd,
              _map(payment.paidInUsd, (v) => Format.money(v, 'USD'))),
        ]),
      if (a.comments.isNotEmpty)
        _section(S.sectionComments, [
          for (final comment in a.comments)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(comment),
            ),
        ]),
      if (a.security case final security?)
        _section(S.sectionSecurity, [
          _row(S.defCode, security.defCode),
          _row(S.nid, security.nid),
          _row(S.counters, security.counters),
          _row(S.signedAt, _map(security.signedAt, Format.localDateTime)),
        ]),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...sections.whereType<Widget>(),
        if (a.checkedAt case final checkedAt?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              S.checkedAt(Format.instant(checkedAt)),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }

  static String? _map(String? value, String Function(String) format) =>
      value == null ? null : format(value);

  /// A titled card, or null when none of its rows has a value.
  static Widget? _section(String title, List<Widget?> rows) {
    final present = rows.whereType<Widget>().toList();
    if (present.isEmpty) return null;
    return _Section(title: title, children: present);
  }

  static Widget? _row(String label, String? value, {bool emphasise = false}) {
    if (value == null || value.trim().isEmpty) return null;
    return _Row(label: label, value: value, emphasise: emphasise);
  }

  static Widget? _item(InvoiceItem item, String? currency) {
    final designation = item.designation;
    final quantity = item.quantity;
    final unitPrice = item.unitPrice;
    final amount = item.amount;
    if (designation == null && amount == null) return null;

    final detail = [
      if (quantity != null && unitPrice != null)
        '${Format.decimal(quantity)} × ${Format.money(unitPrice, currency)}'
      else if (quantity != null)
        Format.decimal(quantity),
      if (item.taxGroups.isNotEmpty) '[${item.taxGroups.join(', ')}]',
    ].join('  ');

    return _Row(
      label: [designation ?? '—', if (detail.isNotEmpty) detail].join('\n'),
      value: amount == null ? '' : Format.money(amount, currency),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const Divider(),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value, this.emphasise = false});

  final String label;
  final String value;
  final bool emphasise;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final valueStyle = emphasise
        ? theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)
        : theme.textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: SelectableText(
              value,
              textAlign: TextAlign.end,
              style: valueStyle,
            ),
          ),
        ],
      ),
    );
  }
}
