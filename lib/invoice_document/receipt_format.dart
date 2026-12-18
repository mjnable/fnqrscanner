/// How the receipt writes numbers and dates: as the DGI's example receipt
/// does (thousands grouped with dots, a decimal comma, dd/MM/yyyy).
///
/// Amounts arrive as decimal strings ("185041321.10") and are only
/// rewritten, never converted to floating point, so no digit changes.
abstract final class ReceiptFormat {
  /// "185041321.10" -> "185.041.321,10"; "4064" -> "4.064". Returns [value]
  /// unchanged when it is not a plain decimal.
  static String decimal(String value) {
    final match = RegExp(r'^(-?)(\d+)(?:\.(\d+))?$').firstMatch(value.trim());
    if (match == null) return value;
    final sign = match.group(1)!;
    final digits = match.group(2)!;
    final fraction = match.group(3);
    final grouped = digits.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => '.',
    );
    return fraction == null ? '$sign$grouped' : '$sign$grouped,$fraction';
  }

  static String money(String amount, String? currency) =>
      currency == null || currency.trim().isEmpty
          ? decimal(amount)
          : '${decimal(amount)} ${currency.trim()}';

  /// SYGDEF's local time "2026-11-30T15:08:11" -> "30/11/2026 15:08:11".
  /// Returns [value] unchanged when it is not in that form.
  static String localDateTime(String value) {
    final match =
        RegExp(r'^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}:\d{2}(?::\d{2})?)')
            .firstMatch(value.trim());
    if (match == null) return value;
    return '${match[3]}/${match[2]}/${match[1]} ${match[4]}';
  }

  /// "2026-11-30" -> "30/11/2026".
  static String date(String value) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value.trim());
    return match == null ? value : '${match[3]}/${match[2]}/${match[1]}';
  }

  /// An ISO 8601 instant in the phone's time zone: "18/12/2026 à 14:32".
  /// Returns null when [value] is not a date-time.
  static String? instant(String value) {
    final parsed = DateTime.tryParse(value);
    if (parsed == null) return null;
    final t = parsed.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.day)}/${two(t.month)}/${t.year} à '
        '${two(t.hour)}:${two(t.minute)}';
  }
}
