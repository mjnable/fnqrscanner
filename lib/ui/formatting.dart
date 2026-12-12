/// Display helpers. Amounts arrive as decimal strings and are only regrouped
/// for reading: never converted to floating point.
abstract final class Format {
  /// "185041321.10" -> "185,041,321.10". Returns [value] unchanged when it is
  /// not a plain decimal.
  static String decimal(String value) {
    final match = RegExp(r'^(-?)(\d+)(\.\d+)?$').firstMatch(value.trim());
    if (match == null) return value;
    final sign = match.group(1)!;
    final digits = match.group(2)!;
    final fraction = match.group(3) ?? '';
    final grouped = digits.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return '$sign$grouped$fraction';
  }

  static String money(String amount, String? currency) =>
      currency == null || currency.isEmpty
          ? decimal(amount)
          : '${decimal(amount)} $currency';

  /// SYGDEF local time "2026-11-30T15:08:11" -> "2026-11-30 15:08:11".
  static String localDateTime(String value) => value.replaceFirst('T', ' ');

  /// An ISO 8601 instant, shown in the phone's time zone.
  static String instant(String value) {
    final parsed = DateTime.tryParse(value);
    if (parsed == null) return value;
    final t = parsed.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)} '
        '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }
}
