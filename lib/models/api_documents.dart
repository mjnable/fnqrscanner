import 'invoice.dart';

/// The answer of `GET /api/invoices?filter[qr]=…`: `[invoice]`, or `[]` when
/// SYGDEF does not know the invoice (its message in `meta.message`).
class InvoiceCollectionDocument {
  const InvoiceCollectionDocument({required this.data, this.metaMessage});

  final List<Invoice> data;
  final String? metaMessage;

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
    );
  }
}

/// One JSON:API error object. Decide on [code] (stable); [detail] is for
/// people and may change.
class ApiError {
  const ApiError({this.status, this.code, this.title, this.detail});

  final String? status;
  final String? code;
  final String? title;
  final String? detail;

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
        ),
    ];
  }
}
