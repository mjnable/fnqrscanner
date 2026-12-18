import 'package:material_ui/material_ui.dart';

import '../invoice_document/receipt_format.dart';
import '../models/invoice.dart';
import 'strings.dart';

/// The invoice's headline facts, under the "verified" check: type and
/// number, seller, date, client and total. Values the API did not return
/// are left out.
class InvoiceHeaderCard extends StatelessWidget {
  const InvoiceHeaderCard({super.key, required this.invoice});

  final Invoice invoice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final a = invoice.attributes;
    final title = [
      if (a.kind case final kind? when kind.trim().isNotEmpty) kind.trim(),
      if (a.number case final number? when number.trim().isNotEmpty)
        number.trim(),
    ].join(' · ');
    final total = a.totals?.totalInclTax;
    final seller = a.seller;

    final rows = <(String, String?)>[
      (S.seller, seller?.name),
      (S.nif, seller?.nif),
      (
        S.issuedAt,
        a.issuedAt == null ? null : ReceiptFormat.localDateTime(a.issuedAt!)
      ),
      (S.client, a.client?.name),
      (S.defCode, a.security?.defCode ?? invoice.id),
    ].where((row) => row.$2 != null && row.$2!.trim().isNotEmpty);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title.isNotEmpty)
              Text(title,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600)),
            if (title.isNotEmpty) const Divider(height: 20),
            for (final (label, value) in rows)
              _Row(label: label, value: value!.trim()),
            if (total != null) ...[
              const Divider(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text(S.totalInclTax,
                        style: theme.textTheme.titleMedium),
                  ),
                  Text(
                    ReceiptFormat.money(total, a.totals?.currency),
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(label,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ),
          Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
