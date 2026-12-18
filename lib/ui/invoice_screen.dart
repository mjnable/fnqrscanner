import 'package:material_ui/material_ui.dart';

import '../invoice_document/invoice_sharer.dart';
import '../invoice_document/receipt.dart';
import 'receipt_view.dart';
import 'share_invoice_button.dart';
import 'strings.dart';

/// The whole verified invoice, laid out like the DGI's printed receipt, with
/// "Share PDF" below it.
class InvoiceScreen extends StatelessWidget {
  const InvoiceScreen({super.key, required this.receipt, required this.sharer});

  final InvoiceReceipt receipt;
  final InvoiceSharer sharer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerHighest,
      appBar: AppBar(title: const Text(S.invoiceTitle)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            // About the proportions of an 80 mm receipt.
            constraints: const BoxConstraints(maxWidth: 440),
            child: ReceiptView(receipt: receipt),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: ShareInvoiceButton(
            receipt: receipt,
            sharer: sharer,
            filled: true,
          ),
        ),
      ),
    );
  }
}
