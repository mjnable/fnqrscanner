import 'invoice.dart';

/// An application's checks this month in one environment (`meta.usage`).
class ApiUsage {
  const ApiUsage(
      {required this.used, this.included, this.remaining, this.periodEnd});

  /// Checks counted this month, the current one included.
  final int used;

  /// Checks the month allows; null when there is no limit (production).
  final int? included;

  /// Checks left this month; null when there is no limit.
  final int? remaining;

  /// The last day of the month (`2026-12-31`), as the API gives it.
  final String? periodEnd;

  /// The usage in [json], or null when it is missing or not readable: usage is
  /// information, and never stops an answer from being shown.
  static ApiUsage? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final used = json['used'];
    final included = json['included'];
    final remaining = json['remaining'];
    final period = json['period'];
    if (used is! int || used < 0) return null;
    if (included != null && (included is! int || included < 0)) return null;
    if (remaining != null && (remaining is! int || remaining < 0)) return null;
    final end = period is Map<String, Object?> ? period['end'] : null;
    return ApiUsage(
      used: used,
      included: included as int?,
      remaining: remaining as int?,
      periodEnd: end is String && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(end)
          ? end
          : null,
    );
  }
}

/// The answer of `GET /api/invoices?filter[qr]=…`: `[invoice]`, or `[]` when
/// SYGDEF does not know the invoice (its message in `meta.message`).
class InvoiceCollectionDocument {
  const InvoiceCollectionDocument({
    required this.data,
    this.metaMessage,
    this.environment,
    this.usage,
  });

  final List<Invoice> data;
  final String? metaMessage;

  /// `meta.environment` as sent: the environment that answered. Null from an
  /// API that does not send it (before environments: production).
  final String? environment;

  /// `meta.usage`, when present and readable.
  final ApiUsage? usage;

  /// Throws [FormatException] when [json] is not such a document.
  factory InvoiceCollectionDocument.fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      throw const FormatException('Body is not a JSON object');
    }
    final data = json['data'];
    if (data is! List) {
      throw const FormatException('"data" is not an array');
    }
    final meta = json['meta'];
    return InvoiceCollectionDocument(
      data: [
        for (final item in data)
          if (item is Map<String, Object?>)
            Invoice.fromJson(item)
          else
            throw const FormatException('"data" item is not an object'),
      ],
      metaMessage: meta is Map<String, Object?> && meta['message'] is String
          ? meta['message']! as String
          : null,
      // Kept as sent, even when it is not a string: the service refuses any
      // answer whose environment is not the build's.
      environment:
          meta is Map<String, Object?> && meta.containsKey('environment')
              ? (meta['environment'] is String
                  ? meta['environment']! as String
                  : '')
              : null,
      usage: meta is Map<String, Object?>
          ? ApiUsage.fromJson(meta['usage'])
          : null,
    );
  }
}

/// One JSON:API error object. Decide on [code] (stable); [detail] is for
/// people and may change.
class ApiError {
  const ApiError({
    this.status,
    this.code,
    this.title,
    this.detail,
    this.scope,
  });

  final String? status;
  final String? code;
  final String? title;
  final String? detail;

  /// `meta.scope` from the FN QR Scanner backend: `user` when the person's
  /// own limit is reached, `service` when the service's is.
  final String? scope;

  /// The `errors` of an error document, or an empty list when [json] has none.
  static List<ApiError> listFrom(Object? json) {
    if (json is! Map<String, Object?>) return const [];
    final errors = json['errors'];
    if (errors is! List) return const [];
    return [
      for (final e in errors.whereType<Map<String, Object?>>())
        ApiError(
          status: e['status'] is String ? e['status']! as String : null,
          code: e['code'] is String ? e['code']! as String : null,
          title: e['title'] is String ? e['title']! as String : null,
          detail: e['detail'] is String ? e['detail']! as String : null,
          scope: switch (e['meta']) {
            {'scope': final String scope} when scope == 'user' ||
                scope == 'service' =>
              scope,
            _ => null,
          },
        ),
    ];
  }
}
