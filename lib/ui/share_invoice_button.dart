import 'dart:async';
import 'dart:developer' as developer;

import 'package:material_ui/material_ui.dart';

import '../invoice_document/invoice_sharer.dart';
import '../invoice_document/receipt.dart';
import 'strings.dart';

/// "Share PDF": builds the PDF and opens the share menu. Disabled while the
/// PDF is being prepared, so one tap shares once.
class ShareInvoiceButton extends StatefulWidget {
  const ShareInvoiceButton({
    super.key,
    required this.receipt,
    required this.sharer,
    this.filled = false,
  });

  final InvoiceReceipt receipt;
  final InvoiceSharer sharer;

  /// A filled (primary) button rather than a tonal one.
  final bool filled;

  @override
  State<ShareInvoiceButton> createState() => _ShareInvoiceButtonState();
}

class _ShareInvoiceButtonState extends State<ShareInvoiceButton> {
  bool _busy = false;

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    final box = context.findRenderObject() as RenderBox?;
    final origin =
        box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    try {
      await widget.sharer.share(widget.receipt, origin: origin);
    } on Object catch (e) {
      // Only the error type: never the invoice.
      developer.log('Share failed: ${e.runtimeType}',
          name: 'fn_qr_scanner.share');
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text(S.shareFailed)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final icon = _busy
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          )
        : const Icon(Icons.share);
    final label = Text(_busy ? S.preparingPdf : S.sharePdf);
    final onPressed = _busy ? null : () => unawaited(_share());
    final style =
        FilledButton.styleFrom(minimumSize: const Size.fromHeight(56));
    return widget.filled
        ? FilledButton.icon(
            onPressed: onPressed, icon: icon, label: label, style: style)
        : FilledButton.tonalIcon(
            onPressed: onPressed, icon: icon, label: label, style: style);
  }
}
