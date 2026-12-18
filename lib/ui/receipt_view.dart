import 'package:barcode_widget/barcode_widget.dart';
import 'package:material_ui/material_ui.dart';

import '../invoice_document/receipt.dart';

/// An [InvoiceReceipt] drawn as a paper receipt: black on white in Roboto
/// Mono, like the DGI's example and the shared PDF, in light and dark mode.
class ReceiptView extends StatelessWidget {
  const ReceiptView({super.key, required this.receipt});

  final InvoiceReceipt receipt;

  static const _ink = Color(0xFF1A1A1A);
  static const _paper = Colors.white;
  static const _fontFamily = 'RobotoMono';
  static const _base = 13.0;

  @override
  Widget build(BuildContext context) {
    return DefaultTextStyle(
      style: const TextStyle(
        fontFamily: _fontFamily,
        fontSize: _base,
        height: 1.45,
        color: _ink,
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
        decoration: BoxDecoration(
          color: _paper,
          borderRadius: BorderRadius.circular(4),
          boxShadow: const [
            BoxShadow(
                color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2)),
          ],
        ),
        child: SelectionArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final line in receipt.lines) _line(line)],
          ),
        ),
      ),
    );
  }

  static Widget _line(ReceiptLine line) => switch (line) {
        ReceiptText(:final text, :final align, :final bold, :final size) =>
          Text(
            text,
            textAlign: align == ReceiptAlign.center
                ? TextAlign.center
                : TextAlign.left,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              fontSize: switch (size) {
                ReceiptSize.small => _base - 2,
                ReceiptSize.normal => _base,
                ReceiptSize.large => _base + 3,
              },
            ),
          ),
        ReceiptPair(:final label, :final value, :final bold) => Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 5, child: Text(label, style: _weight(bold))),
              const SizedBox(width: 8),
              Expanded(
                flex: 6,
                child: Text(value,
                    textAlign: TextAlign.right, style: _weight(bold)),
              ),
            ],
          ),
        ReceiptItemRow(
          :final name,
          :final quantityTimesPrice,
          :final amount,
          :final header
        ) =>
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: Text(name, style: _weight(header))),
                const SizedBox(width: 6),
                Expanded(
                  flex: 4,
                  child: Text(quantityTimesPrice,
                      textAlign: TextAlign.center, style: _weight(header)),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 3,
                  child: Text(amount,
                      textAlign: TextAlign.right, style: _weight(header)),
                ),
              ],
            ),
          ),
        ReceiptRule(:final dashed) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: dashed
                ? const _DashedLine()
                : const Divider(height: 1, thickness: 1, color: _ink),
          ),
        ReceiptGap() => const SizedBox(height: 10),
        ReceiptQr(:final data) => Center(
            child: Semantics(
              label: 'QR code',
              child: BarcodeWidget(
                barcode: Barcode.qrCode(),
                data: data,
                width: 160,
                height: 160,
                color: Colors.black,
                backgroundColor: _paper,
              ),
            ),
          ),
      };

  static TextStyle _weight(bool bold) =>
      TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.w400);
}

class _DashedLine extends StatelessWidget {
  const _DashedLine();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const dash = 6.0;
        const gap = 4.0;
        final count = (constraints.maxWidth / (dash + gap)).floor();
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < count; i++)
              const SizedBox(
                width: dash,
                height: 1,
                child: ColoredBox(color: ReceiptView._ink),
              ),
          ],
        );
      },
    );
  }
}
